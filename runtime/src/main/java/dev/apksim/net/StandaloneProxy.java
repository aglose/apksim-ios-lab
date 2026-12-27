package dev.apksim.net;

import java.io.BufferedInputStream;
import java.io.BufferedOutputStream;
import java.io.BufferedReader;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.Closeable;
import java.io.EOFException;
import java.io.IOException;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.io.OutputStream;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.net.ServerSocket;
import java.net.Socket;
import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.nio.file.Path;
import java.security.GeneralSecurityException;
import java.security.Principal;
import java.security.PrivateKey;
import java.security.cert.X509Certificate;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicLong;
import java.util.function.Consumer;
import javax.net.ssl.KeyManager;
import javax.net.ssl.SSLContext;
import javax.net.ssl.SSLSocket;
import javax.net.ssl.SSLSocketFactory;
import javax.net.ssl.X509ExtendedKeyManager;

/**
 * Lightweight per-session loopback HTTP/CONNECT proxy that exposes apksim's network engine
 * ({@link DeviceCa}, {@link Conditions}, {@link Recording} HAR record/replay, {@link TrafficCounters},
 * and inspector events) to out-of-process runners such as the macOS iOS backends via
 * {@code --ios-net-proxy HOST:PORT --ios-ca-cert PATH}.
 *
 * <p>Unlike {@link Net}, whose static state serves a single JVM app instance, each {@code StandaloneProxy}
 * owns isolated conditions, counters, recordings, and open sockets so multiple concurrent {@code serve}
 * sessions never interfere with one another.
 */
public final class StandaloneProxy implements Closeable {
  private static final int CONNECT_TIMEOUT_MS = 15_000;
  private static final int READ_TIMEOUT_MS = 60_000;
  /** What a recording keeps of a body, as NetEngine's does; what passes through is not limited. */
  private static final int MAX_BODY_CAPTURE = 32 << 20;
  private static final int MAX_LISTED = 200;
  private static final String HOST_PATTERN = "[A-Za-z0-9._-]{1,253}|[0-9A-Fa-f:.]{2,45}";
  private static final Set<String> DEFAULT_REDACT = Set.of("authorization", "proxy-authorization", "cookie", "set-cookie");

  /** Configuration for {@link #start(Path, Options)}. */
  public record Options(
      int port,
      String initialProfile,
      Path recordHar,
      Path replayHar,
      boolean mitmTls,
      boolean allowLoopback,
      Consumer<String> onEvent) {
    public static Options defaults() {
      return new Options(0, "online", null, null, false, false, null);
    }
  }

  private final ServerSocket server;
  private final Path caCertPath;
  private final DeviceCa ca;
  private final SSLContext serverTls;
  private final boolean allowLoopback;
  private final boolean mitmTls;
  private final Recording recorder;
  private final Recording replayer;
  private final Consumer<String> onEvent;
  private final Map<Socket, String> tlsHostNames = new ConcurrentHashMap<>();
  /** Plain sockets only: closing a TLS one from another thread waits for a write in progress on it. */
  private final Set<Socket> openSockets = ConcurrentHashMap.newKeySet();
  private final List<String> failures = new CopyOnWriteArrayList<>();
  private final List<String> unmatched = new CopyOnWriteArrayList<>();
  private final AtomicLong rxBytes = new AtomicLong();
  private final AtomicLong txBytes = new AtomicLong();
  private final AtomicInteger requests = new AtomicInteger();
  private final AtomicInteger failureCount = new AtomicInteger();
  private volatile Conditions conditions;
  private volatile boolean closed;

  private StandaloneProxy(Path caDir, Options opt) throws IOException {
    synchronized (StandaloneProxy.class) {  // sessions share the folder: two that make its CA at once mix up its files
      this.ca = DeviceCa.ensure(caDir);
    }
    this.caCertPath = caDir.resolve("ca.crt").toAbsolutePath().normalize();
    this.allowLoopback = opt.allowLoopback();
    this.onEvent = opt.onEvent();
    this.conditions = opt.initialProfile() == null || opt.initialProfile().isBlank()
        ? Conditions.ONLINE
        : Conditions.parse(opt.initialProfile());

    Recording.Match match = new Recording.Match(Set.of("method", "url", "body"), Set.of(), Set.of(), DEFAULT_REDACT);
    this.recorder = opt.recordHar() != null ? new Recording(opt.recordHar(), match) : null;
    this.replayer = opt.replayHar() != null ? Recording.load(opt.replayHar(), match) : null;
    this.mitmTls = opt.mitmTls() || recorder != null || replayer != null || onEvent != null;

    try {
      SSLContext ctx = SSLContext.getInstance("TLS");
      ctx.init(new KeyManager[] {new DynamicKeys()}, null, null);
      this.serverTls = ctx;
    } catch (GeneralSecurityException e) {
      throw new IOException("failed to initialize StandaloneProxy TLS context: " + e.getMessage(), e);
    }
    this.server = new ServerSocket(Math.max(0, opt.port()), 128, InetAddress.getLoopbackAddress());
  }

  /** Starts a proxy on an ephemeral loopback port with default online conditions. */
  public static StandaloneProxy start(Path caDir) throws IOException {
    return start(caDir, Options.defaults());
  }

  /** Starts a proxy with the given options. */
  public static StandaloneProxy start(Path caDir, Options options) throws IOException {
    StandaloneProxy proxy = new StandaloneProxy(caDir, options == null ? Options.defaults() : options);
    Thread acceptThread = new Thread(proxy::acceptLoop, "apksim-ios-proxy");
    acceptThread.setDaemon(true);
    acceptThread.start();
    return proxy;
  }

  public int port() {
    return server.getLocalPort();
  }

  public String hostPort() {
    return "127.0.0.1:" + port();
  }

  public Path caCertPath() {
    return caCertPath;
  }

  public String conditionsName() {
    return conditions.name();
  }

  public long rxBytes() {
    return rxBytes.get();
  }

  public long txBytes() {
    return txBytes.get();
  }

  public int requestCount() {
    return requests.get();
  }

  public int failureCount() {
    return failureCount.get();
  }

  /** Applies a network condition profile (`online|offline|3g|lossy|latency MS|bandwidth KBPS`). */
  public void setConditions(String spec) {
    Conditions next = Conditions.parse(spec);
    Conditions prev = this.conditions;
    this.conditions = next;
    if (next.offline() || (!prev.shaped() && next.shaped())) {
      closeOpenSockets();
    }
  }

  /**
   * Handles a line-oriented {@code network ...} control command (accepting with or without a leading {@code network}
   * token) and returns a single-line reply matching {@link Net#command(String[])}.
   */
  public String command(String line) {
    if (line == null || line.isBlank()) return statusLine();
    String[] parts = line.strip().split("\\s+");
    int start = parts[0].equals("network") ? 1 : 0;
    if (start >= parts.length || parts[start].equals("status")) return statusLine();
    String sub = parts[start];
    return switch (sub) {
      case "failures" -> {
        boolean clear = start + 1 < parts.length && parts[start + 1].equals("clear");
        List<String> all = List.copyOf(failures);  // connections add to it meanwhile, which breaks a subList
        String reply = all.isEmpty()
            ? "0 failed"
            : failureCount.get() + " failed: " + String.join("; ", all.subList(0, Math.min(10, all.size())));
        if (clear) {
          failures.clear();
          failureCount.set(0);
        }
        yield reply;
      }
      case "unmatched" -> {
        boolean clear = start + 1 < parts.length && parts[start + 1].equals("clear");
        String reply = unmatched.isEmpty() ? "no unmatched requests" : String.join("; ", unmatched);
        if (clear) unmatched.clear();
        yield reply;
      }
      case "save" -> {
        if (recorder == null) yield "error: not recording to a HAR file";
        try {
          recorder.save();
          yield "saved " + recorder.entries.size() + " entries to " + recorder.path;
        } catch (IOException e) {
          yield "error: failed to save HAR: " + e.getMessage();
        }
      }
      case "reconnect" -> {
        int n = closeOpenSockets();
        yield "network: " + n + " connection" + (n == 1 ? "" : "s") + " closed";
      }
      default -> {
        try {
          String spec = String.join(" ", Arrays.copyOfRange(parts, start, parts.length));
          setConditions(spec);
          yield "network: " + conditions.describe();
        } catch (IllegalArgumentException e) {
          yield "error: " + e.getMessage();
        }
      }
    };
  }

  private String statusLine() {
    String mode = replayer != null ? "replay" : recorder != null ? "record" : "live";
    return "network: " + mode + ", " + conditions.describe()
        + "; " + requests.get() + " requests, " + failureCount.get() + " failed, "
        + txBytes.get() + " tx / " + rxBytes.get() + " rx bytes";
  }

  public int closeOpenSockets() {
    int count = 0;
    for (Socket s : List.copyOf(openSockets)) {
      if (openSockets.remove(s)) {
        closeQuietly(s);
        count++;
      }
    }
    return count;
  }

  @Override
  public void close() {
    if (closed) return;
    closed = true;
    try {
      server.close();
    } catch (IOException ignored) {
    }
    closeOpenSockets();
    if (recorder != null) {
      try {
        recorder.save();
      } catch (IOException e) {
        System.err.println("[apksim] standalone proxy failed to save HAR: " + e.getMessage());
      }
    }
  }

  // ------------------------------------------------------------------ Accept & dispatch

  private void acceptLoop() {
    while (!closed) {
      try {
        Socket client = server.accept();
        Thread.ofVirtual().name("apksim-ios-proxy-conn").start(() -> handleClient(client));
      } catch (IOException e) {
        if (closed || server.isClosed()) return;
        try {
          Thread.sleep(50);
        } catch (InterruptedException ie) {
          Thread.currentThread().interrupt();
          return;
        }
      }
    }
  }

  /** One end of a connection: `socket` is `raw`, or the TLS layer over it. */
  private record End(Socket raw, Socket socket, InputStream in, OutputStream out) {
    static End of(Socket raw, Socket socket) throws IOException {
      return new End(raw, socket, new BufferedInputStream(socket.getInputStream(), 1 << 14),
          new BufferedOutputStream(socket.getOutputStream(), 1 << 15));
    }
  }

  /** Adds a socket to those that offline, reconnect and close() end; one made after close() ends here. */
  private void track(Socket s) throws IOException {
    openSockets.add(s);
    if (closed) throw new IOException("the proxy is closed");
  }

  private void handleClient(Socket client) {
    try {
      track(client);
      client.setTcpNoDelay(true);
      client.setSoTimeout(READ_TIMEOUT_MS);
      End end = End.of(client, client);
      String reqLine = readLine(end.in(), 8192);
      if (reqLine == null || reqLine.isEmpty()) return;
      String[] parts = reqLine.split(" ");
      if (parts.length != 3 || !parts[2].startsWith("HTTP/1.")) {
        sendError(end.out(), 400, "Bad Request", "not a valid HTTP proxy request");
        return;
      }
      if (parts[0].equals("CONNECT")) {
        handleConnect(end, parts[1]);
      } else {
        handlePlainHttp(end, parts[0], parts[1], parts[2]);
      }
    } catch (IOException | RuntimeException ignored) {
      // client closed or network error
    } finally {
      openSockets.remove(client);
      closeQuietly(client);
    }
  }

  // ------------------------------------------------------------------ CONNECT (HTTPS)

  private void handleConnect(End client, String target) throws IOException {
    OutputStream out = client.out();
    readHeaders(client.in());
    int colon = target.lastIndexOf(':');
    String host = colon <= 0 ? "" : target.substring(0, colon);
    if (host.startsWith("[") && host.endsWith("]")) host = host.substring(1, host.length() - 1);
    int port;
    try {
      port = Integer.parseInt(target.substring(colon + 1));
    } catch (NumberFormatException e) {
      port = -1;
    }
    if (!host.matches(HOST_PATTERN) || port < 1 || port > 65535) {
      sendError(out, 400, "Bad Request", "CONNECT expects host:port");
      return;
    }
    Conditions cond = this.conditions;
    if (cond.offline()) {
      recordFailure(host, port, "offline");
      sendError(out, 503, "Service Unavailable", "network offline");
      return;
    }
    if (cond.refuse()) {
      recordFailure(host, port, "connection refused by lossy profile");
      sendError(out, 502, "Bad Gateway", "connection refused by network conditions");
      return;
    }
    InetAddress resolved = null;
    if (replayer == null) {
      try {
        resolved = resolveAllowed(host);
      } catch (IOException e) {
        recordFailure(host, port, "DNS failed: " + e.getMessage());
        sendError(out, 502, "Bad Gateway", "DNS lookup failed");
        return;
      }
      if (resolved == null) {
        recordFailure(host, port, "loopback target refused");
        sendError(out, 403, "Forbidden", "loopback target refused");
        return;
      }
    }

    if (!mitmTls) {
      tunnel(client, host, resolved, port, false);
      return;
    }

    // MITM TLS for HAR record/replay/inspector events
    out.write(ESTABLISHED);
    out.flush();
    String first = firstLine(client.in());
    if (first == null) return;
    if (first.charAt(0) != 0x16) {  // not a TLS record: an app also asks for a tunnel for ws://, and for its own protocols
      if (first.matches("[A-Z]+ [^ ]+ HTTP/1[.][01]")) handleTunnelledHttp(client, "http", host, resolved, port);
      else if (replayer == null) tunnel(client, host, resolved, port, true);
      else recordFailure(host, port, "neither TLS nor HTTP: a replay has no answer for it");
      return;
    }
    // What was read ahead of the TLS layer goes to it first.
    byte[] ahead = client.in().readNBytes(client.in().available());
    SSLSocket tlsClient = (SSLSocket) serverTls.getSocketFactory().createSocket(client.raw(), new ByteArrayInputStream(ahead), true);
    tlsHostNames.put(tlsClient, host);
    try {
      try {
        tlsClient.setSoTimeout(CONNECT_TIMEOUT_MS);
        tlsClient.startHandshake();
      } catch (IOException e) {
        recordFailure(host, port, "TLS handshake failed: " + e.getMessage());
        return;
      }
      tlsClient.setSoTimeout(READ_TIMEOUT_MS);
      handleTunnelledHttp(End.of(client.raw(), tlsClient), "https", host, resolved, port);
    } finally {
      tlsHostNames.remove(tlsClient);
      closeQuietly(tlsClient);
    }
  }

  private static final byte[] ESTABLISHED = "HTTP/1.1 200 Connection established\r\n\r\n".getBytes(StandardCharsets.US_ASCII);

  /** What the client says first, left unread: its first line when that starts as an HTTP request's does, else one byte; null at the end. */
  private static String firstLine(InputStream in) throws IOException {
    in.mark(8192);
    StringBuilder b = new StringBuilder();
    int c = in.read();
    boolean text = c >= 'A' && c <= 'Z';
    while (c >= 0 && b.length() < 8191) {
      b.append((char) c);
      if (!text) break;
      c = in.read();
      if (c < ' ') break;
    }
    in.reset();
    return b.isEmpty() ? null : b.toString();
  }

  /** Passes a connection's bytes on both ways, unread; `established`: the client has had its 200. */
  private void tunnel(End client, String host, InetAddress to, int port, boolean established) throws IOException {
    Socket upstream = new Socket();
    try {
      try {
        track(upstream);
        upstream.setTcpNoDelay(true);
        Conditions.sleep(conditions.rtt());
        upstream.connect(new InetSocketAddress(to, port), CONNECT_TIMEOUT_MS);
      } catch (IOException e) {
        recordFailure(host, port, e.getMessage());
        if (!established) sendError(client.out(), 502, "Bad Gateway", "connect failed: " + e.getMessage());
        return;
      }
      if (!established) {
        client.out().write(ESTABLISHED);
        client.out().flush();
      }
      client.raw().setSoTimeout(0);
      pipeBidirectional(client, End.of(upstream, upstream));
    } finally {
      openSockets.remove(upstream);
      closeQuietly(upstream);
    }
  }

  // ------------------------------------------------------------------ Plain HTTP & decrypted HTTPS

  /** An app's request: its head, and its body still on the connection until {@link #passRequestBody} or {@link #turnAway} reads it. */
  private static final class Request {
    final End client;
    final String method;
    final String target;
    final String url;
    final String version;
    final List<String[]> headers;
    final Framing framing;
    boolean bodyRead;
    /** Whether the answer's head is written: there is no other answer to give then. */
    boolean answered;

    Request(End client, String method, String target, String url, String version) throws IOException {
      this.client = client;
      this.method = method;
      this.target = target;
      this.url = url;
      this.version = version;
      this.headers = readHeaders(client.in());
      Framing f = Framing.of(headers);
      this.framing = f;
      this.bodyRead = !f.chunked() && f.length() <= 0;
    }

    /** Whether the client waits for a 100 before it sends the body. */
    boolean expects() {
      return !bodyRead && "100-continue".equalsIgnoreCase(header(headers, "expect"));
    }
  }

  private void handlePlainHttp(End client, String method, String uriText, String version) throws IOException {
    OutputStream out = client.out();
    URI uri;
    try {
      uri = URI.create(uriText);
    } catch (IllegalArgumentException e) {
      sendError(out, 400, "Bad Request", "invalid proxy URI");
      return;
    }
    String host = uri.getHost();
    if (host != null && host.startsWith("[")) host = host.substring(1, host.length() - 1);
    int port = uri.getPort() > 0 ? uri.getPort() : 80;
    if (host == null || !host.matches(HOST_PATTERN) || port > 65535 || !"http".equalsIgnoreCase(uri.getScheme())) {
      sendError(out, 400, "Bad Request", "invalid host");
      return;
    }
    String pathAndQuery = (uri.getRawPath() == null || uri.getRawPath().isEmpty() ? "/" : uri.getRawPath())
        + (uri.getRawQuery() == null ? "" : "?" + uri.getRawQuery());
    Request q = new Request(client, method, pathAndQuery, "http://" + formatHostPort(host, port, 80) + pathAndQuery, version);
    Conditions cond = this.conditions;
    if (cond.offline()) {
      recordFailure(host, port, "offline");
      turnAway(q, 503, "Service Unavailable", "network offline");
      return;
    }
    if (cond.refuse()) {
      recordFailure(host, port, "connection refused by lossy profile");
      turnAway(q, 502, "Bad Gateway", "connection refused by network conditions");
      return;
    }
    InetAddress resolved = null;
    if (replayer == null) {
      try {
        resolved = resolveAllowed(host);
      } catch (IOException e) {
        recordFailure(host, port, "DNS failed: " + e.getMessage());
        turnAway(q, 502, "Bad Gateway", "DNS lookup failed");
        return;
      }
      if (resolved == null) {
        recordFailure(host, port, "loopback target refused");
        turnAway(q, 403, "Forbidden", "loopback target refused");
        return;
      }
    }
    executeHttpExchange(q, "http", host, resolved, port);
  }

  /** One exchange, then the connection closes: no keep-alive framing for a client and a server to read differently. */
  private void handleTunnelledHttp(End client, String scheme, String host, InetAddress resolved, int port) throws IOException {
    String line = readLine(client.in(), 8192);
    if (line == null || line.isEmpty()) return;
    String[] parts = line.split(" ");
    if (parts.length != 3 || !parts[2].startsWith("HTTP/1.")) {
      sendError(client.out(), 400, "Bad Request", "malformed HTTP request");
      return;
    }
    String pathAndQuery = parts[1].startsWith("/") ? parts[1] : "/" + parts[1];
    String fullUrl = scheme + "://" + formatHostPort(host, port, scheme.equals("https") ? 443 : 80) + pathAndQuery;
    executeHttpExchange(new Request(client, parts[0], pathAndQuery, fullUrl, parts[2]), scheme, host, resolved, port);
  }

  private void executeHttpExchange(Request q, String scheme, String host, InetAddress resolved, int port) throws IOException {
    requests.incrementAndGet();
    long t0 = System.currentTimeMillis();
    Conditions cond = this.conditions;
    if (cond.offline()) {
      recordFailure(host, port, "offline");
      turnAway(q, 503, "Service Unavailable", "network offline");
      return;
    }
    Conditions.sleep(cond.rtt());
    if (cond.reset()) {
      recordFailure(host, port, "connection reset by lossy profile");
      return;
    }
    OutputStream clientOut = q.client.out();
    NetEngine.Capture sent = new NetEngine.Capture(recorder != null ? MAX_BODY_CAPTURE : 0);

    if (replayer != null) {
      passRequestBody(q, OutputStream.nullOutputStream(), sent);
      Recording.Entry hit = replayer.find(q.method, q.url, q.headers, sent.sha256());
      if (hit == null || hit.truncated) {
        String miss = q.method + " " + q.url;
        if (unmatched.size() < MAX_LISTED) unmatched.add(miss);
        recordFailure(host, port, "unmatched replay: " + miss);
        byte[] msg = ((hit == null ? "No recorded response for " : "Too big to have been recorded: ") + miss + "\n").getBytes(StandardCharsets.UTF_8);
        String resp = "HTTP/1.1 599 No Recorded Response\r\nContent-Type: text/plain\r\nContent-Length: "
            + msg.length + "\r\nConnection: close\r\n\r\n";
        clientOut.write(resp.getBytes(StandardCharsets.ISO_8859_1));
        clientOut.write(msg);
        clientOut.flush();
        emitEvent(q.method, q.url, 599, System.currentTimeMillis() - t0, msg.length, "unmatched replay");
        return;
      }
      byte[] body = hit.respBody == null ? new byte[0] : hit.respBody;
      String statusText = hit.statusText == null || hit.statusText.isEmpty() ? Net.statusText(hit.status) : hit.statusText;
      Framing framing = new Framing(body.length, false);
      if (bodiless(q.method, hit.status)) framing = Framing.of(hit.respHeaders);  // the length the server gave
      writeHead(q, hit.status, statusText, hit.respHeaders, framing, "X-Apksim-Replay: recorded\r\n");
      if (!bodiless(q.method, hit.status)) copyBody(new ByteArrayInputStream(body), framing, clientOut, false, new NetEngine.Capture(0), false);
      clientOut.flush();
      emitEvent(q.method, q.url, hit.status, System.currentTimeMillis() - t0, body.length, null);
      return;
    }

    // Live upstream forwarding
    Socket raw = new Socket();
    Socket upstream = raw;
    try {
      track(raw);
      raw.setTcpNoDelay(true);
      raw.connect(new InetSocketAddress(resolved, port), CONNECT_TIMEOUT_MS);
      if ("https".equals(scheme)) {
        SSLSocket sslUp = (SSLSocket) ((SSLSocketFactory) SSLSocketFactory.getDefault()).createSocket(raw, host, port, true);
        upstream = sslUp;
        javax.net.ssl.SSLParameters sslParams = sslUp.getSSLParameters();
        sslParams.setEndpointIdentificationAlgorithm("HTTPS");
        sslUp.setSSLParameters(sslParams);
        sslUp.setSoTimeout(CONNECT_TIMEOUT_MS);
        sslUp.startHandshake();
      }
      upstream.setSoTimeout(READ_TIMEOUT_MS);
      End up = End.of(raw, upstream);

      StringBuilder reqHead = new StringBuilder(q.method).append(' ').append(q.target).append(' ').append(q.version).append("\r\n");
      for (String[] h : q.headers) {
        String lower = h[0].toLowerCase(Locale.ROOT);
        if (lower.equals("proxy-connection") || lower.equals("proxy-authorization") || lower.equals("connection")
            || lower.equals("transfer-encoding") || lower.equals("content-length") || lower.equals("expect")) continue;
        reqHead.append(h[0]).append(": ").append(h[1]).append("\r\n");
      }
      if (header(q.headers, "host") == null) {
        reqHead.append("Host: ").append(formatHostPort(host, port, scheme.equals("https") ? 443 : 80)).append("\r\n");
      }
      if (q.framing.chunked()) reqHead.append("Transfer-Encoding: chunked\r\n");
      else if (q.framing.length() >= 0) reqHead.append("Content-Length: ").append(q.framing.length()).append("\r\n");
      String connection = header(q.headers, "connection");
      boolean upgrade = connection != null && connection.toLowerCase(Locale.ROOT).contains("upgrade");
      reqHead.append(upgrade ? "Connection: Upgrade\r\n\r\n" : "Connection: close\r\n\r\n");
      up.out().write(reqHead.toString().getBytes(StandardCharsets.ISO_8859_1));
      up.out().flush();
      passRequestBody(q, up.out(), sent);

      String statusLine;
      int statusCode;
      List<String[]> respHeaders;
      do {  // past 100 Continue and 103 Early Hints
        statusLine = readLine(up.in(), 8192);
        if (statusLine == null) throw new EOFException("upstream closed without status");
        statusCode = parseStatusCode(statusLine);
        respHeaders = readHeaders(up.in());
      } while (statusCode >= 100 && statusCode < 200 && statusCode != 101);
      String statusText = parseStatusText(statusLine);

      if (statusCode == 101) {  // a WebSocket: what follows is not HTTP
        StringBuilder head = new StringBuilder("HTTP/1.1 101 ").append(statusText).append("\r\n");
        for (String[] h : respHeaders) head.append(h[0]).append(": ").append(h[1]).append("\r\n");
        q.answered = true;
        clientOut.write(head.append("\r\n").toString().getBytes(StandardCharsets.ISO_8859_1));
        clientOut.flush();
        emitEvent(q.method, q.url, 101, System.currentTimeMillis() - t0, 0, null);
        q.client.socket().setSoTimeout(0);
        upstream.setSoTimeout(0);
        pipeBidirectional(q.client, up);
        return;
      }

      Framing framing = Framing.of(respHeaders);
      NetEngine.Capture got = new NetEngine.Capture(recorder != null ? MAX_BODY_CAPTURE : 0);
      boolean chunk = writeHead(q, statusCode, statusText, respHeaders, framing, "");
      long size = bodiless(q.method, statusCode) ? 0 : copyBody(up.in(), framing, clientOut, chunk, got, false);
      long elapsed = System.currentTimeMillis() - t0;
      if (recorder != null) {
        Recording.Entry entry = new Recording.Entry();
        entry.method = q.method;
        entry.url = q.url;
        entry.reqHeaders = redactHeaders(q.headers);
        entry.reqBody = sent.kept();
        entry.reqTruncated = sent.truncated();
        entry.reqSha = sent.sha256();
        entry.status = statusCode;
        entry.statusText = statusText;
        entry.respHeaders = redactHeaders(respHeaders);
        entry.respBody = got.kept();
        entry.truncated = got.truncated();
        entry.respSize = size;
        entry.timeMs = elapsed;
        recorder.add(entry);  // before the answer's last bytes go out: an app that has them may save the HAR at once
      }
      clientOut.flush();
      emitEvent(q.method, q.url, statusCode, elapsed, size, null);
    } catch (IOException e) {
      String why = e.getMessage() == null ? e.toString() : e.getMessage();
      recordFailure(host, port, why);
      emitEvent(q.method, q.url, 0, System.currentTimeMillis() - t0, 0, why);
      if (!q.answered) turnAway(q, 502, "Bad Gateway", "upstream error: " + why);
      else if (!q.version.equals("HTTP/1.1")) q.client.raw().setSoLinger(true, 0);  // a reset: such a client takes any other end for the body's
    } finally {
      openSockets.remove(raw);
      closeQuietly(upstream);
      closeQuietly(raw);
    }
  }

  /** Whether an answer has no body, whatever its headers say. */
  private static boolean bodiless(String method, int status) {
    return "HEAD".equals(method) || status == 204 || status == 304;
  }

  /** The answer's head, its body's framing ours; whether the body goes out in chunks (its length is not known). */
  private static boolean writeHead(Request q, int status, String statusText, List<String[]> headers, Framing framing, String more) throws IOException {
    StringBuilder head = new StringBuilder("HTTP/1.1 ").append(status).append(' ').append(statusText).append("\r\n");
    for (String[] h : headers) {
      String lower = h[0].toLowerCase(Locale.ROOT);
      if (lower.equals("transfer-encoding") || lower.equals("content-length") || lower.equals("connection")) continue;
      head.append(h[0]).append(": ").append(h[1]).append("\r\n");
    }
    boolean chunk = framing.length() < 0 && !bodiless(q.method, status) && q.version.equals("HTTP/1.1");
    if (chunk) head.append("Transfer-Encoding: chunked\r\n");
    else if (framing.length() >= 0 && status != 204) head.append("Content-Length: ").append(framing.length()).append("\r\n");
    head.append(more).append("Connection: close\r\n\r\n");
    q.answered = true;
    q.client.out().write(head.toString().getBytes(StandardCharsets.ISO_8859_1));
    return chunk;
  }

  /** The request's body on to `out`, framed as it came. */
  private void passRequestBody(Request q, OutputStream out, NetEngine.Capture seen) throws IOException {
    if (q.expects()) {
      q.client.out().write("HTTP/1.1 100 Continue\r\n\r\n".getBytes(StandardCharsets.US_ASCII));
      q.client.out().flush();
    }
    if (q.bodyRead) return;
    OutputStream to = new Upload(out);
    copyBody(q.client.in(), q.framing, to, q.framing.chunked(), seen, true);
    to.flush();
    q.bodyRead = true;
  }

  /** A server that stops taking a request's body may have answered it: the rest goes nowhere, and reading the answer says what became of it. */
  private static final class Upload extends java.io.FilterOutputStream {
    Upload(OutputStream out) {
      super(out);
    }

    @Override
    public void write(byte[] b, int off, int len) {
      try {
        out.write(b, off, len);
      } catch (IOException e) {
        out = OutputStream.nullOutputStream();
      }
    }

    @Override
    public void flush() {
      try {
        out.flush();
      } catch (IOException e) {
        out = OutputStream.nullOutputStream();
      }
    }
  }

  /** An error for an answer, once the body is read: closing with some of it unread resets the connection, and the answer is lost. */
  private void turnAway(Request q, int code, String reason, String detail) throws IOException {
    if (!q.expects()) passRequestBody(q, OutputStream.nullOutputStream(), null);
    sendError(q.client.out(), code, reason, detail);
  }

  private void emitEvent(String method, String url, int status, long ms, long bytes, String err) {
    Consumer<String> cb = this.onEvent;
    if (cb == null) return;
    String json = "{\"method\":" + quoteJson(method) + ",\"url\":" + quoteJson(url)
        + ",\"status\":" + status + ",\"ms\":" + ms + ",\"bytes\":" + bytes
        + (err != null ? ",\"error\":" + quoteJson(err) : "") + "}";
    try {
      cb.accept(json);
    } catch (RuntimeException ignored) {
    }
  }

  private void recordFailure(String host, int port, String why) {
    failureCount.incrementAndGet();
    if (failures.size() < MAX_LISTED) failures.add((host + ":" + port + " " + why).replaceAll("[\\r\\n]+", " "));
  }

  private static List<String[]> redactHeaders(List<String[]> headers) {
    List<String[]> out = new ArrayList<>(headers.size());
    for (String[] h : headers) {
      if (DEFAULT_REDACT.contains(h[0].toLowerCase(Locale.ROOT))) {
        out.add(new String[] {h[0], Recording.REDACTED});
      } else {
        out.add(h);
      }
    }
    return out;
  }

  // ------------------------------------------------------------------ Bidirectional tunnel pipe

  private void pipeBidirectional(End client, End upstream) {
    boolean reset = conditions.reset();  // rolled once: at every read, hardly a download would get to its end
    try {
      Thread down = Thread.ofVirtual().name("apksim-ios-proxy-down").start(() -> copyShaped(upstream, client, false, reset));
      copyShaped(client, upstream, true, false);
      down.join();
    } catch (InterruptedException e) {
      Thread.currentThread().interrupt();
    }
  }

  private void copyShaped(End from, End to, boolean upload, boolean reset) {
    byte[] buf = new byte[1 << 14];
    try {
      for (int n; (n = from.in().read(buf)) >= 0; ) {
        if (reset || conditions.offline()) break;
        passed(n, upload);
        to.out().write(buf, 0, n);
        to.out().flush();
      }
      if (!reset && !conditions.offline()) {
        to.socket().shutdownOutput();
        return;
      }
    } catch (IOException | UnsupportedOperationException e) {
      // both ends go
    }
    closeQuietly(to.raw());
    closeQuietly(from.raw());
  }

  /** Counts bytes that pass, and takes the time they take under the conditions there are now. */
  private void passed(int n, boolean upload) {
    Conditions cond = this.conditions;
    Conditions.pace(n, upload ? cond.upKbps() : cond.downKbps());
    (upload ? txBytes : rxBytes).addAndGet(n);
    TrafficCounters.record(upload, n, false);
  }

  // ------------------------------------------------------------------ Resolution & HTTP helpers

  private InetAddress resolveAllowed(String host) throws IOException {
    String lower = host.toLowerCase(Locale.ROOT);
    if (!allowLoopback && (lower.equals("localhost") || lower.endsWith(".localhost"))) return null;
    InetAddress[] all = InetAddress.getAllByName(host);
    if (all.length == 0) throw new IOException("no address for " + host);
    if (!allowLoopback) {
      for (InetAddress a : all) {
        if (a.isLoopbackAddress() || a.isAnyLocalAddress() || a.isLinkLocalAddress()) return null;
      }
    }
    return all[0];
  }

  private static String formatHostPort(String host, int port, int defaultPort) {
    String h = host.indexOf(':') >= 0 ? "[" + host + "]" : host;
    return port == defaultPort ? h : h + ":" + port;
  }

  private static String readLine(InputStream in, int max) throws IOException {
    ByteArrayOutputStream b = new ByteArrayOutputStream(128);
    int c;
    while ((c = in.read()) != -1) {
      if (c == '\n') break;
      b.write(c);
      if (b.size() > max) throw new IOException("HTTP line too long");
    }
    if (c == -1 && b.size() == 0) return null;
    String s = b.toString(StandardCharsets.ISO_8859_1);
    return s.endsWith("\r") ? s.substring(0, s.length() - 1) : s;
  }

  private static List<String[]> readHeaders(InputStream in) throws IOException {
    List<String[]> out = new ArrayList<>();
    int total = 0;
    while (true) {
      String line = readLine(in, 16 * 1024);
      if (line == null) throw new EOFException("the connection ended in the headers");
      if (line.isEmpty()) return out;
      total += line.length();
      if (total > 64 * 1024 || out.size() > 200) throw new IOException("HTTP headers too long");
      int colon = line.indexOf(':');
      if (colon > 0) {
        out.add(new String[] {line.substring(0, colon).trim(), line.substring(colon + 1).trim()});
      }
    }
  }

  private static String header(List<String[]> headers, String name) {
    for (String[] h : headers) if (h[0].equalsIgnoreCase(name)) return h[1];
    return null;
  }

  /** Where a body ends: after `length` bytes, at its last chunk, or (length -1, not chunked) with the connection. */
  private record Framing(long length, boolean chunked) {
    static Framing of(List<String[]> headers) throws IOException {
      long length = -1;
      for (String[] h : headers) {
        if (h[0].equalsIgnoreCase("transfer-encoding") && h[1].toLowerCase(Locale.ROOT).contains("chunked")) return new Framing(-1, true);
        if (!h[0].equalsIgnoreCase("content-length")) continue;
        if (!h[1].matches("[0-9]{1,18}") || length >= 0 && length != Long.parseLong(h[1])) throw new IOException("bad Content-Length: " + h[1]);
        length = Long.parseLong(h[1]);
      }
      return new Framing(length, false);
    }
  }

  /**
   * Passes a body on as it comes (`chunk`: in chunks) and returns its size; `seen` null: only read past. What there is of
   * it is flushed before each wait for more, but not its end, which the caller flushes. Throws when the connection ends
   * before the body does.
   */
  private long copyBody(InputStream in, Framing framing, OutputStream out, boolean chunk, NetEngine.Capture seen, boolean upload)
      throws IOException {
    byte[] buf = new byte[1 << 14];
    long size = 0;
    out.flush();
    long left = framing.chunked() ? chunkSize(in) : framing.length();
    while (left != 0) {
      out.flush();
      int n = in.read(buf, 0, left < 0 ? buf.length : (int) Math.min(buf.length, left));
      if (n < 0) {
        if (left < 0) break;
        throw new EOFException("the connection ended before the body did");
      }
      if (seen != null) {
        passed(n, upload);
        seen.write(buf, 0, n);
      }
      size += n;
      if (chunk) out.write((Integer.toHexString(n) + "\r\n").getBytes(StandardCharsets.US_ASCII));
      out.write(buf, 0, n);
      if (chunk) out.write(CRLF);
      if (left > 0) left -= n;
      if (left == 0 && framing.chunked()) {
        out.flush();
        if (!"".equals(readLine(in, 16))) throw new IOException("bad chunk");
        left = chunkSize(in);
      }
    }
    if (framing.chunked()) readHeaders(in);  // trailers
    if (chunk) out.write("0\r\n\r\n".getBytes(StandardCharsets.US_ASCII));
    return size;
  }

  private static final byte[] CRLF = {'\r', '\n'};

  private static long chunkSize(InputStream in) throws IOException {
    String line = readLine(in, 1024);
    String hex = line == null ? "" : line.split(";", 2)[0].strip();
    if (!hex.matches("[0-9A-Fa-f]{1,15}")) throw new IOException("bad chunk size");
    return Long.parseLong(hex, 16);
  }

  private static int parseStatusCode(String line) {
    String[] p = line.split(" ", 3);
    if (p.length >= 2) {
      try {
        return Integer.parseInt(p[1]);
      } catch (NumberFormatException ignored) {
      }
    }
    return 502;
  }

  private static String parseStatusText(String line) {
    String[] p = line.split(" ", 3);
    return p.length >= 3 ? p[2] : Net.statusText(parseStatusCode(line));
  }

  private static void sendError(OutputStream out, int code, String reason, String detail) throws IOException {
    String safe = detail == null ? "" : detail.replaceAll("[\\r\\n]+", " ");
    byte[] body = (safe + "\n").getBytes(StandardCharsets.UTF_8);
    String resp = "HTTP/1.1 " + code + " " + reason
        + "\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: " + body.length
        + "\r\nX-Apksim-Error: " + safe + "\r\nConnection: close\r\n\r\n";
    out.write(resp.getBytes(StandardCharsets.ISO_8859_1));
    out.write(body);
    out.flush();
  }

  private static String quoteJson(String s) {
    if (s == null) return "null";
    StringBuilder b = new StringBuilder("\"");
    for (int i = 0; i < s.length(); i++) {
      char c = s.charAt(i);
      switch (c) {
        case '"' -> b.append("\\\"");
        case '\\' -> b.append("\\\\");
        case '\n' -> b.append("\\n");
        case '\r' -> b.append("\\r");
        case '\t' -> b.append("\\t");
        default -> {
          if (c < 0x20) b.append(String.format("\\u%04x", (int) c));
          else b.append(c);
        }
      }
    }
    return b.append('"').toString();
  }

  private static void closeQuietly(Socket s) {
    if (s == null) return;
    try {
      s.close();
    } catch (IOException ignored) {
    }
  }

  /** Dynamic leaf certificate key manager backed by {@link DeviceCa}. */
  private final class DynamicKeys extends X509ExtendedKeyManager {
    @Override
    public String chooseServerAlias(String keyType, Principal[] issuers, Socket socket) {
      return "EC".equals(keyType) ? tlsHostNames.get(socket) : null;
    }

    @Override
    public X509Certificate[] getCertificateChain(String alias) {
      try {
        return new X509Certificate[] {ca.leaf(alias), ca.certificate()};
      } catch (GeneralSecurityException e) {
        return null;
      }
    }

    @Override
    public PrivateKey getPrivateKey(String alias) {
      return ca.leafKey();
    }

    @Override public String[] getServerAliases(String keyType, Principal[] issuers) { return null; }
    @Override public String[] getClientAliases(String keyType, Principal[] issuers) { return null; }
    @Override public String chooseClientAlias(String[] keyType, Principal[] issuers, Socket socket) { return null; }
  }

  /**
   * CLI entry point for running the standalone proxy alongside an external runner:
   * {@code java -cp ... dev.apksim.net.StandaloneProxy --ca-dir DIR [--port N] [--profile SPEC] [--record HAR] [--replay HAR]}.
   */
  public static void main(String[] args) throws Exception {
    Path caDir = Path.of("work/ios/ca");
    int port = 0;
    String profile = "online";
    Path recordHar = null;
    Path replayHar = null;
    boolean mitm = false;
    boolean allowLoopback = false;
    for (int i = 0; i < args.length; i++) {
      switch (args[i]) {
        case "--ca-dir" -> caDir = Path.of(args[++i]);
        case "--port" -> port = Integer.parseInt(args[++i]);
        case "--profile" -> profile = args[++i];
        case "--record" -> recordHar = Path.of(args[++i]);
        case "--replay" -> replayHar = Path.of(args[++i]);
        case "--mitm" -> mitm = true;
        case "--allow-loopback" -> allowLoopback = true;
        default -> throw new IllegalArgumentException("unknown StandaloneProxy option: " + args[i]);
      }
    }
    try (StandaloneProxy proxy = start(caDir, new Options(port, profile, recordHar, replayHar, mitm, allowLoopback, null))) {
      System.err.println("[apksim] net proxy " + proxy.hostPort() + " ca " + proxy.caCertPath());
      System.err.flush();
      BufferedReader in = new BufferedReader(new InputStreamReader(System.in, StandardCharsets.UTF_8));
      for (String line; (line = in.readLine()) != null; ) {
        String trimmed = line.strip();
        if (trimmed.equals("quit")) {
          System.out.println("ok");
          System.out.flush();
          break;
        }
        System.out.println(proxy.command(trimmed));
        System.out.flush();
      }
    }
  }
}
