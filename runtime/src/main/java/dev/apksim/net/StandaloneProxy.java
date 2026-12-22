package dev.apksim.net;

import java.io.BufferedInputStream;
import java.io.BufferedReader;
import java.io.ByteArrayOutputStream;
import java.io.Closeable;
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
  private static final int MAX_BODY_CAPTURE = 4 << 20;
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
    this.ca = DeviceCa.ensure(caDir);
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
        String reply = failures.isEmpty()
            ? "0 failed"
            : failures.size() + " failed: " + String.join("; ", failures.subList(0, Math.min(10, failures.size())));
        if (clear) {
          failures.clear();
          failureCount.set(0);
        }
        yield "network: " + reply;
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

  private void handleClient(Socket client) {
    openSockets.add(client);
    try {
      client.setTcpNoDelay(true);
      client.setSoTimeout(READ_TIMEOUT_MS);
      BufferedInputStream in = new BufferedInputStream(client.getInputStream(), 1 << 14);
      OutputStream out = client.getOutputStream();
      String reqLine = readLine(in, 8192);
      if (reqLine == null || reqLine.isEmpty()) return;
      String[] parts = reqLine.split(" ");
      if (parts.length != 3 || !parts[2].startsWith("HTTP/1.")) {
        sendError(out, 400, "Bad Request", "not a valid HTTP proxy request");
        return;
      }
      if (parts[0].equals("CONNECT")) {
        handleConnect(client, in, out, parts[1]);
      } else {
        handlePlainHttp(client, in, out, parts[0], parts[1], parts[2]);
      }
    } catch (IOException | RuntimeException ignored) {
      // client closed or network error
    } finally {
      tlsHostNames.remove(client);
      openSockets.remove(client);
      closeQuietly(client);
    }
  }

  // ------------------------------------------------------------------ CONNECT (HTTPS)

  private void handleConnect(Socket client, BufferedInputStream in, OutputStream out, String target) throws IOException {
    readHeaders(in);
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
      Socket upstream = new Socket();
      openSockets.add(upstream);
      try {
        upstream.setTcpNoDelay(true);
        Conditions.sleep(cond.rtt());
        upstream.connect(new InetSocketAddress(resolved, port), CONNECT_TIMEOUT_MS);
      } catch (IOException e) {
        openSockets.remove(upstream);
        closeQuietly(upstream);
        recordFailure(host, port, e.getMessage());
        sendError(out, 502, "Bad Gateway", "connect failed: " + e.getMessage());
        return;
      }
      out.write("HTTP/1.1 200 Connection established\r\n\r\n".getBytes(StandardCharsets.US_ASCII));
      out.flush();
      client.setSoTimeout(0);
      try {
        pipeBidirectional(client, in, out, upstream);
      } finally {
        openSockets.remove(upstream);
        closeQuietly(upstream);
      }
      return;
    }

    // MITM TLS for HAR record/replay/inspector events
    out.write("HTTP/1.1 200 Connection established\r\n\r\n".getBytes(StandardCharsets.US_ASCII));
    out.flush();
    SSLSocket tlsClient = (SSLSocket) serverTls.getSocketFactory().createSocket(client, host, port, true);
    tlsClient.setUseClientMode(false);
    tlsHostNames.put(tlsClient, host);
    openSockets.add(tlsClient);
    try {
      tlsClient.setSoTimeout(CONNECT_TIMEOUT_MS);
      tlsClient.startHandshake();
      tlsClient.setSoTimeout(READ_TIMEOUT_MS);
      BufferedInputStream tlsIn = new BufferedInputStream(tlsClient.getInputStream(), 1 << 14);
      OutputStream tlsOut = tlsClient.getOutputStream();
      handleDecryptedHttpLoop(tlsIn, tlsOut, "https", host, resolved, port);
    } catch (IOException e) {
      recordFailure(host, port, "TLS handshake failed: " + e.getMessage());
    } finally {
      tlsHostNames.remove(tlsClient);
      openSockets.remove(tlsClient);
      closeQuietly(tlsClient);
    }
  }

  // ------------------------------------------------------------------ Plain HTTP & decrypted HTTPS

  private void handlePlainHttp(Socket client, BufferedInputStream in, OutputStream out,
      String method, String uriText, String version) throws IOException {
    URI uri;
    try {
      uri = URI.create(uriText);
    } catch (IllegalArgumentException e) {
      sendError(out, 400, "Bad Request", "invalid proxy URI");
      return;
    }
    String host = uri.getHost();
    int port = uri.getPort() > 0 ? uri.getPort() : 80;
    if (host == null || !host.matches(HOST_PATTERN)) {
      sendError(out, 400, "Bad Request", "invalid host");
      return;
    }
    List<String[]> reqHeaders = readHeaders(in);
    byte[] reqBody = readHttpBody(in, reqHeaders);
    String pathAndQuery = (uri.getRawPath() == null || uri.getRawPath().isEmpty() ? "/" : uri.getRawPath())
        + (uri.getRawQuery() == null ? "" : "?" + uri.getRawQuery());
    String fullUrl = "http://" + formatHostPort(host, port, 80) + pathAndQuery;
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
    executeHttpExchange(out, "http", host, resolved, port, method, pathAndQuery, fullUrl, version, reqHeaders, reqBody);
  }

  private void handleDecryptedHttpLoop(BufferedInputStream in, OutputStream out,
      String scheme, String host, InetAddress resolved, int port) throws IOException {
    while (!closed) {
      String line = readLine(in, 8192);
      if (line == null || line.isEmpty()) return;
      String[] parts = line.split(" ");
      if (parts.length != 3 || !parts[2].startsWith("HTTP/1.")) {
        sendError(out, 400, "Bad Request", "malformed HTTP request");
        return;
      }
      List<String[]> reqHeaders = readHeaders(in);
      byte[] reqBody = readHttpBody(in, reqHeaders);
      String pathAndQuery = parts[1].startsWith("/") ? parts[1] : "/" + parts[1];
      String fullUrl = scheme + "://" + formatHostPort(host, port, scheme.equals("https") ? 443 : 80) + pathAndQuery;
      executeHttpExchange(out, scheme, host, resolved, port, parts[0], pathAndQuery, fullUrl, parts[2], reqHeaders, reqBody);
      // One exchange per loop iteration cleanly signals Connection: close to avoid ambiguous keep-alive framing.
      return;
    }
  }

  private void executeHttpExchange(OutputStream clientOut, String scheme, String host, InetAddress resolved, int port,
      String method, String pathAndQuery, String fullUrl, String version,
      List<String[]> reqHeaders, byte[] reqBody) throws IOException {
    requests.incrementAndGet();
    long t0 = System.currentTimeMillis();
    Conditions cond = this.conditions;
    if (cond.offline()) {
      recordFailure(host, port, "offline");
      sendError(clientOut, 503, "Service Unavailable", "network offline");
      return;
    }
    if (cond.refuse()) {
      recordFailure(host, port, "connection refused by lossy profile");
      sendError(clientOut, 502, "Bad Gateway", "connection refused by network conditions");
      return;
    }
    Conditions.sleep(cond.rtt());
    if (cond.reset()) {
      recordFailure(host, port, "connection reset by lossy profile");
      return;
    }

    txBytes.addAndGet(reqBody.length);
    TrafficCounters.record(true, reqBody.length, false);
    Conditions.pace(reqBody.length, cond.upKbps());

    if (replayer != null) {
      String bodySha = Recording.sha256(reqBody);
      Recording.Entry hit = replayer.find(method, fullUrl, reqHeaders, bodySha);
      if (hit == null) {
        String miss = method + " " + fullUrl;
        unmatched.add(miss);
        recordFailure(host, port, "unmatched replay: " + miss);
        byte[] msg = ("No recorded response for " + miss + "\n").getBytes(StandardCharsets.UTF_8);
        String resp = "HTTP/1.1 599 No Recorded Response\r\nContent-Type: text/plain\r\nContent-Length: "
            + msg.length + "\r\nConnection: close\r\n\r\n";
        clientOut.write(resp.getBytes(StandardCharsets.ISO_8859_1));
        clientOut.write(msg);
        clientOut.flush();
        emitEvent(method, fullUrl, 599, System.currentTimeMillis() - t0, msg.length, "unmatched replay");
        return;
      }
      byte[] body = hit.respBody == null ? new byte[0] : hit.respBody;
      Conditions.pace(body.length, cond.downKbps());
      StringBuilder head = new StringBuilder("HTTP/1.1 ")
          .append(hit.status).append(' ')
          .append(hit.statusText == null || hit.statusText.isEmpty() ? Net.statusText(hit.status) : hit.statusText)
          .append("\r\n");
      for (String[] h : hit.respHeaders) {
        String lower = h[0].toLowerCase(Locale.ROOT);
        if (lower.equals("transfer-encoding") || lower.equals("content-length") || lower.equals("connection")) continue;
        head.append(h[0]).append(": ").append(h[1]).append("\r\n");
      }
      head.append("X-Apksim-Replay: recorded\r\n");
      head.append("Content-Length: ").append(body.length).append("\r\nConnection: close\r\n\r\n");
      clientOut.write(head.toString().getBytes(StandardCharsets.ISO_8859_1));
      clientOut.write(body);
      clientOut.flush();
      rxBytes.addAndGet(body.length);
      TrafficCounters.record(false, body.length, false);
      emitEvent(method, fullUrl, hit.status, System.currentTimeMillis() - t0, body.length, null);
      return;
    }

    // Live upstream forwarding
    Socket upstream = null;
    try {
      Socket raw = new Socket();
      raw.setTcpNoDelay(true);
      raw.connect(new InetSocketAddress(resolved, port), CONNECT_TIMEOUT_MS);
      if ("https".equals(scheme)) {
        SSLSocket sslUp = (SSLSocket) ((SSLSocketFactory) SSLSocketFactory.getDefault()).createSocket(raw, host, port, true);
        javax.net.ssl.SSLParameters sslParams = sslUp.getSSLParameters();
        sslParams.setEndpointIdentificationAlgorithm("HTTPS");
        sslUp.setSSLParameters(sslParams);
        sslUp.setSoTimeout(CONNECT_TIMEOUT_MS);
        sslUp.startHandshake();
        sslUp.setSoTimeout(READ_TIMEOUT_MS);
        upstream = sslUp;
      } else {
        raw.setSoTimeout(READ_TIMEOUT_MS);
        upstream = raw;
      }
      openSockets.add(upstream);

      OutputStream upOut = upstream.getOutputStream();
      StringBuilder reqHead = new StringBuilder(method).append(' ').append(pathAndQuery).append(' ').append(version).append("\r\n");
      boolean hasHost = false;
      for (String[] h : reqHeaders) {
        String lower = h[0].toLowerCase(Locale.ROOT);
        if (lower.equals("proxy-connection") || lower.equals("proxy-authorization") || lower.equals("connection")
            || lower.equals("transfer-encoding") || lower.equals("content-length")) continue;
        if (lower.equals("host")) hasHost = true;
        reqHead.append(h[0]).append(": ").append(h[1]).append("\r\n");
      }
      if (!hasHost) reqHead.append("Host: ").append(formatHostPort(host, port, scheme.equals("https") ? 443 : 80)).append("\r\n");
      if (reqBody.length > 0) reqHead.append("Content-Length: ").append(reqBody.length).append("\r\n");
      reqHead.append("Connection: close\r\n\r\n");
      upOut.write(reqHead.toString().getBytes(StandardCharsets.ISO_8859_1));
      if (reqBody.length > 0) upOut.write(reqBody);
      upOut.flush();

      BufferedInputStream upIn = new BufferedInputStream(upstream.getInputStream(), 1 << 14);
      String statusLine = readLine(upIn, 8192);
      if (statusLine == null) {
        recordFailure(host, port, "upstream closed without status");
        sendError(clientOut, 502, "Bad Gateway", "upstream closed connection");
        return;
      }
      int statusCode = parseStatusCode(statusLine);
      String statusText = parseStatusText(statusLine);
      List<String[]> respHeaders = readHeaders(upIn);
      byte[] respBody = readHttpResponseBody(upIn, respHeaders, method, statusCode);
      long elapsed = System.currentTimeMillis() - t0;

      Conditions.pace(respBody.length, cond.downKbps());
      if (cond.reset()) {
        recordFailure(host, port, "connection reset before response");
        return;
      }

      StringBuilder outHead = new StringBuilder("HTTP/1.1 ").append(statusCode).append(' ').append(statusText).append("\r\n");
      for (String[] h : respHeaders) {
        String lower = h[0].toLowerCase(Locale.ROOT);
        if (lower.equals("transfer-encoding") || lower.equals("content-length") || lower.equals("connection")) continue;
        outHead.append(h[0]).append(": ").append(h[1]).append("\r\n");
      }
      outHead.append("Content-Length: ").append(respBody.length).append("\r\nConnection: close\r\n\r\n");
      clientOut.write(outHead.toString().getBytes(StandardCharsets.ISO_8859_1));
      clientOut.write(respBody);
      clientOut.flush();

      rxBytes.addAndGet(respBody.length);
      TrafficCounters.record(false, respBody.length, false);
      if (recorder != null) {
        Recording.Entry entry = new Recording.Entry();
        entry.method = method;
        entry.url = fullUrl;
        entry.reqHeaders = redactHeaders(reqHeaders);
        entry.reqBody = reqBody;
        entry.reqSha = Recording.sha256(reqBody);
        entry.status = statusCode;
        entry.statusText = statusText;
        entry.respHeaders = redactHeaders(respHeaders);
        entry.respBody = respBody;
        entry.timeMs = elapsed;
        recorder.add(entry);
      }
      emitEvent(method, fullUrl, statusCode, elapsed, respBody.length, null);
    } catch (IOException e) {
      recordFailure(host, port, e.getMessage());
      emitEvent(method, fullUrl, 0, System.currentTimeMillis() - t0, 0, e.getMessage());
      sendError(clientOut, 502, "Bad Gateway", "upstream error: " + e.getMessage());
    } finally {
      if (upstream != null) {
        openSockets.remove(upstream);
        closeQuietly(upstream);
      }
    }
  }

  private void emitEvent(String method, String url, int status, long ms, int bytes, String err) {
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
    if (failures.size() < 200) failures.add(host + ":" + port + " " + why);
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

  private void pipeBidirectional(Socket client, InputStream clientIn, OutputStream clientOut, Socket upstream) {
    try {
      InputStream upIn = upstream.getInputStream();
      OutputStream upOut = upstream.getOutputStream();
      Thread down = Thread.ofVirtual().name("apksim-ios-proxy-down").start(() -> copyShaped(upIn, clientOut, client, upstream, false));
      copyShaped(clientIn, upOut, upstream, client, true);
      down.join();
    } catch (IOException ignored) {
    } catch (InterruptedException e) {
      Thread.currentThread().interrupt();
    }
  }

  private void copyShaped(InputStream in, OutputStream out, Socket to, Socket from, boolean upload) {
    byte[] buf = new byte[1 << 14];
    try {
      for (int n; (n = in.read(buf)) >= 0; ) {
        Conditions cond = this.conditions;
        if (cond.offline() || cond.reset()) {
          closeQuietly(to);
          closeQuietly(from);
          return;
        }
        Conditions.pace(n, upload ? cond.upKbps() : cond.downKbps());
        out.write(buf, 0, n);
        out.flush();
        if (upload) txBytes.addAndGet(n);
        else rxBytes.addAndGet(n);
        TrafficCounters.record(upload, n, false);
      }
      try {
        to.shutdownOutput();
      } catch (IOException | UnsupportedOperationException e) {
        closeQuietly(to);
      }
    } catch (IOException e) {
      closeQuietly(to);
      closeQuietly(from);
    }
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
      if (line == null || line.isEmpty()) return out;
      total += line.length();
      if (total > 64 * 1024 || out.size() > 200) throw new IOException("HTTP headers too long");
      int colon = line.indexOf(':');
      if (colon > 0) {
        out.add(new String[] {line.substring(0, colon).trim(), line.substring(colon + 1).trim()});
      }
    }
  }

  private static byte[] readHttpBody(InputStream in, List<String[]> headers) throws IOException {
    boolean chunked = false;
    long contentLength = -1;
    for (String[] h : headers) {
      if (h[0].equalsIgnoreCase("transfer-encoding") && h[1].toLowerCase(Locale.ROOT).contains("chunked")) chunked = true;
      if (h[0].equalsIgnoreCase("content-length")) {
        try {
          contentLength = Long.parseLong(h[1].trim());
        } catch (NumberFormatException ignored) {
        }
      }
    }
    if (chunked) return readChunked(in);
    if (contentLength <= 0) return new byte[0];
    int len = (int) Math.min(contentLength, MAX_BODY_CAPTURE);
    return readExact(in, len);
  }

  private static byte[] readHttpResponseBody(InputStream in, List<String[]> headers, String method, int status) throws IOException {
    if ("HEAD".equalsIgnoreCase(method) || status == 204 || status == 304 || (status >= 100 && status < 200)) {
      return new byte[0];
    }
    boolean chunked = false;
    long contentLength = -1;
    for (String[] h : headers) {
      if (h[0].equalsIgnoreCase("transfer-encoding") && h[1].toLowerCase(Locale.ROOT).contains("chunked")) chunked = true;
      if (h[0].equalsIgnoreCase("content-length")) {
        try {
          contentLength = Long.parseLong(h[1].trim());
        } catch (NumberFormatException ignored) {
        }
      }
    }
    if (chunked) return readChunked(in);
    if (contentLength >= 0) return readExact(in, (int) Math.min(contentLength, MAX_BODY_CAPTURE));
    ByteArrayOutputStream out = new ByteArrayOutputStream();
    byte[] buf = new byte[8192];
    int n;
    while ((n = in.read(buf)) >= 0) {
      if (out.size() + n > MAX_BODY_CAPTURE) {
        out.write(buf, 0, MAX_BODY_CAPTURE - out.size());
        break;
      }
      out.write(buf, 0, n);
    }
    return out.toByteArray();
  }

  private static byte[] readExact(InputStream in, int len) throws IOException {
    byte[] buf = new byte[len];
    int pos = 0;
    while (pos < len) {
      int n = in.read(buf, pos, len - pos);
      if (n < 0) break;
      pos += n;
    }
    return pos == len ? buf : Arrays.copyOf(buf, pos);
  }

  private static byte[] readChunked(InputStream in) throws IOException {
    ByteArrayOutputStream out = new ByteArrayOutputStream();
    while (true) {
      String line = readLine(in, 1024);
      if (line == null) break;
      int semi = line.indexOf(';');
      String hex = (semi >= 0 ? line.substring(0, semi) : line).trim();
      if (hex.isEmpty()) continue;
      int size = Integer.parseInt(hex, 16);
      if (size <= 0) {
        readHeaders(in); // trailing headers
        break;
      }
      byte[] chunk = readExact(in, Math.min(size, MAX_BODY_CAPTURE - out.size()));
      out.write(chunk);
      readLine(in, 16); // CRLF after chunk
      if (out.size() >= MAX_BODY_CAPTURE) break;
    }
    return out.toByteArray();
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
