package dev.apksim.serve;

import dev.apksim.ios.IosArchive;
import dev.apksim.net.StandaloneProxy;
import java.io.BufferedInputStream;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.InetAddress;
import java.net.ServerSocket;
import java.net.Socket;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.SecureRandom;
import java.time.Duration;
import java.util.ArrayList;
import java.util.Base64;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.zip.ZipEntry;
import java.util.zip.ZipOutputStream;

/**
 * End-to-end checks for multi-platform iOS support in {@link Catalog}, {@link Session},
 * {@link SlotPack}, {@link StandaloneProxy}, and {@link Serve} (including Linux serve -> Mac Beam
 * guidance and full mock-runner WebSocket streaming when {@code scripts/ios_mock_runner.py} exists).
 */
public final class ServeIosCheck {
  private static int passed;

  public static void main(String[] args) throws Exception {
    Path tmp = Files.createTempDirectory("apksim-serve-ios-check-");
    try {
      testCatalogMultiPlatform(tmp);
      testCatalogNamesAndChanges(tmp);
      testSessionCheckAllowlist();
      testSlotPackIosContainer(tmp);
      testStandaloneProxy(tmp);
      testProxyTransfers(tmp);
      testServeApiAndBeamFlow(tmp);
      testServeSessionsApart(tmp);
      System.out.println("ServeIosCheck: all " + passed + " checks passed");
    } finally {
      deleteRec(tmp);
    }
  }

  // ------------------------------------------------------------------ 1. Catalog

  private static void testCatalogMultiPlatform(Path tmp) throws Exception {
    Path appsDir = Files.createDirectories(tmp.resolve("apps"));
    Path state = Files.createDirectories(tmp.resolve("state"));

    Path apk = appsDir.resolve("Demo.apk");
    writeZip(apk, Map.of("AndroidManifest.xml", new byte[] {3, 0, 8, 0}));

    Path simIpa = appsDir.resolve("SimDemo.ipa");
    writeZip(simIpa, Map.of(
        "Payload/SimDemo.app/Info.plist", xmlPlist("com.example.sim-demo", "SimDemo", "SimDemo", "iphonesimulator"),
        "Payload/SimDemo.app/SimDemo", thinMachO64(7, false)));

    Path encIpa = appsDir.resolve("Encrypted.ipa");
    writeZip(encIpa, Map.of(
        "Payload/Encrypted.app/Info.plist", xmlPlist("com.example.enc", "Encrypted", "Encrypted", "iphoneos"),
        "Payload/Encrypted.app/Encrypted", thinMachO64(2, true)));

    Path appDir = Files.createDirectories(appsDir.resolve("FolderApp.app"));
    Files.write(appDir.resolve("Info.plist"), xmlPlist("com.example.folder", "FolderApp", "FolderApp", "iphonesimulator"));
    Files.write(appDir.resolve("FolderApp"), thinMachO64(7, false));

    Catalog catalog = new Catalog(List.of(appsDir.toString()), state, "serve", 64 << 20);
    List<Catalog.App> listed = catalog.listed();
    eq(4, listed.size(), "catalog listed count");

    Catalog.App foundApk = listed.stream().filter(a -> a.name().equals("Demo.apk")).findFirst().orElseThrow();
    Catalog.App foundSim = listed.stream().filter(a -> a.name().equals("SimDemo.ipa")).findFirst().orElseThrow();
    Catalog.App foundEnc = listed.stream().filter(a -> a.name().equals("Encrypted.ipa")).findFirst().orElseThrow();
    Catalog.App foundDir = listed.stream().filter(a -> a.name().equals("FolderApp.app")).findFirst().orElseThrow();

    eq("android", catalog.meta(foundApk).platform(), "apk platform");
    eq("ios", catalog.meta(foundSim).platform(), "sim ipa platform");
    eq("simulator", catalog.meta(foundSim).iosTarget(), "sim ipa target");
    eq("com.example.sim-demo", catalog.meta(foundSim).bundleId(), "sim ipa bundleId");
    eq(false, catalog.meta(foundSim).encrypted(), "sim ipa not encrypted");
    eq(true, catalog.meta(foundEnc).encrypted(), "enc ipa encrypted");
    eq("unsupported", catalog.meta(foundEnc).recommendedBackend(), "enc ipa unsupported");
    eq("ios", catalog.meta(foundDir).platform(), ".app dir platform");
    check(catalog.sha256(foundDir.path()).matches("[0-9a-f]{64}"), ".app dir sha256");

    // Upload a .ipa and verify extension, byHash, and zip-slip refusal
    byte[] ipaBytes = Files.readAllBytes(simIpa);
    Catalog.App uploaded = catalog.upload(new ByteArrayInputStream(ipaBytes), ipaBytes.length, "Uploaded.ipa", List.of());
    check(uploaded.path().getFileName().toString().endsWith(".ipa"), "uploaded ipa preserves .ipa suffix");
    String sha = catalog.sha256(uploaded.path());
    check(catalog.hasBuild(sha), "hasBuild true for uploaded .ipa");
    check(catalog.byHash(sha, "Again.ipa", List.of()) != null, "byHash finds uploaded .ipa");
    check(catalog.find(uploaded.id()) != null, "find resolves uploaded .ipa ref");

    // Zip-slip upload rejected
    Path badZip = tmp.resolve("evil.ipa");
    writeZip(badZip, Map.of(
        "Payload/Evil.app/Info.plist", xmlPlist("com.example.evil", "Evil", "Evil", "iphonesimulator"),
        "Payload/../../escape.txt", "x".getBytes(StandardCharsets.UTF_8)));
    byte[] badBytes = Files.readAllBytes(badZip);
    expectThrows(() -> catalog.upload(new ByteArrayInputStream(badBytes), badBytes.length, "Evil.ipa", List.of()),
        "zip-slip ipa upload rejected");

    // Launch options validation
    List<String> iosOpts = Catalog.launchOptions(List.of("--ios-backend", "coresim", "--ios-profile", "diet", "--ios-device", "iPhone 16 Pro"));
    eq(6, iosOpts.size(), "ios launch options accepted");
    expectThrows(() -> Catalog.launchOptions(List.of("--ios-backend", "bogus")), "invalid --ios-backend rejected");
    eq(2, Catalog.launchOptions(List.of("--ios-keep", "photos,contacts")).size(), "--ios-keep accepted");
    expectThrows(() -> Catalog.launchOptions(List.of("--ios-keep", "photos --fresh")), "only names in --ios-keep");
    expectThrows(() -> Catalog.launchOptions(List.of("--ios-net-proxy", "127.0.0.1:9999")), "--ios-net-proxy refused from user");
    expectThrows(() -> Catalog.launchOptions(List.of("--ios-ca-cert", "/etc/passwd")), "--ios-ca-cert refused from user");
    expectThrows(() -> Catalog.launchOptions(List.of("--plugin", "opengl")), "--plugin refused from user");
    passed++;
  }

  /** What a build is comes from the file, not from what somebody called it; and a .app directory may change in place. */
  private static void testCatalogNamesAndChanges(Path tmp) throws Exception {
    Path dir = Files.createDirectories(tmp.resolve("names"));
    List<String> wrong = new ArrayList<>();
    Path apk = dir.resolve("a.apk");
    writeZip(apk, Map.of("AndroidManifest.xml", new byte[] {3, 0, 8, 0}));
    Path ipa = dir.resolve("b.ipa");
    writeZip(ipa, Map.of(
        "Payload/B.app/Info.plist", xmlPlist("com.example.b", "B", "B", "iphonesimulator"),
        "Payload/B.app/B", thinMachO64(7, false)));
    com.sun.net.httpserver.HttpServer files = com.sun.net.httpserver.HttpServer.create(new java.net.InetSocketAddress(InetAddress.getLoopbackAddress(), 0), 0);
    files.createContext("/", x -> {
      byte[] b = Files.readAllBytes(x.getRequestURI().getPath().contains("ios") ? ipa : apk);
      x.sendResponseHeaders(200, b.length);
      try (OutputStream o = x.getResponseBody()) {
        o.write(b);
      }
    });
    files.start();
    try {
      String at = "http://127.0.0.1:" + files.getAddress().getPort();
      Path list = dir.resolve("apps.txt");
      Files.writeString(list, at + "/android/1 com.example.app\n" + at + "/ios/b.ipa?sig=1.2 My App\n" + at + "/ios/2 Other App\n");
      Catalog catalog = new Catalog(List.of(list.toString()), Files.createDirectories(tmp.resolve("names-state")), "serve", 64 << 20);
      for (Catalog.App a : catalog.listed()) {
        boolean ios = a.url().contains("/ios/");
        if (a.url().contains(".ipa") != catalog.meta(a).isIos()) wrong.add(a.name() + " (" + a.url() + "), not downloaded yet, is taken for " + catalog.meta(a).platform());
        Path got = catalog.file(a, what -> {}, () -> false);
        // The launcher goes by the file's extension.
        if (got.toString().endsWith(".ipa") != ios) wrong.add(a.name() + " (" + a.url() + ") is stored as " + got.getFileName());
        if (catalog.metaOfPath(got, a.name()).isIos() != ios) wrong.add(a.name() + " is taken for " + catalog.metaOfPath(got, a.name()).platform());
        eq(got, catalog.file(a, what -> {}, () -> false), "downloaded once");
      }
      byte[] bytes = Files.readAllBytes(apk);
      Catalog.App up = catalog.upload(new ByteArrayInputStream(bytes), bytes.length, "com.example.app", List.of());
      if (catalog.meta(up).isIos()) wrong.add("an APK uploaded as com.example.app is taken for iOS: " + catalog.meta(up));
      // The launcher wants a Payload/ in an .ipa: an app at the top of its archive is an .app.zip.
      Path top = dir.resolve("top.zip");
      writeZip(top, Map.of("T.app/Info.plist", xmlPlist("com.example.t", "T", "T", "iphonesimulator"), "T.app/T", thinMachO64(7, false)));
      bytes = Files.readAllBytes(top);
      up = catalog.upload(new ByteArrayInputStream(bytes), bytes.length, "Nightly.zip", List.of());
      if (!up.path().toString().endsWith(".app.zip")) wrong.add("an app at the top of its archive is stored as " + up.path().getFileName());

      Path app = Files.createDirectories(dir.resolve("Edited.app"));
      Files.createDirectories(app.resolve("Assets/deep"));
      Files.write(app.resolve("Info.plist"), xmlPlist("com.example.edited", "Edited", "Edited", "iphonesimulator"));
      Files.write(app.resolve("Edited"), thinMachO64(7, false));
      Files.writeString(app.resolve("Assets/deep/x.txt"), "one");
      String before = catalog.sha256(app);
      eq("coresim", catalog.metaOfPath(app, "Edited.app").recommendedBackend(), "before");
      Thread.sleep(20);
      Files.writeString(app.resolve("Assets/deep/x.txt"), "two");
      if (catalog.sha256(app).equals(before)) wrong.add("a file changed in a .app directory leaves its SHA-256 as it was: the Mac runs the old build");
      Files.write(app.resolve("Edited"), thinMachO64(2, false));
      if (!"uikitmac".equals(catalog.metaOfPath(app, "Edited.app").recommendedBackend())) wrong.add("a .app directory's new binary is not looked at");
    } finally {
      files.stop(0);
    }
    check(wrong.isEmpty(), "catalog:\n  " + String.join("\n  ", wrong));
    passed++;
  }

  // ------------------------------------------------------------------ 2. Session.check

  private static void testSessionCheckAllowlist() {
    String[] allowed = {
        "home", "lock", "unlock", "biometrics match", "biometrics nomatch", "biometrics enroll",
        "appearance dark", "appearance light", "locale fr-FR", "timezone America/New_York",
        "location 37.7749 -122.4194", "location none", "open myapp://detail/1",
        "rotate left", "rotate landscape", "device phone",
        "network online", "network offline", "network 3g", "network lossy", "network latency 150",
        "network bandwidth 1000", "network status", "network failures",
        "tap 100 200", "swipe 10 20 30 40 300", "drag 10 20 30 40", "pinch 200 400 50 150 250",
        "type hello world", "key ENTER", "tap-text Sign In", "permission grant camera", "permission reset"
    };
    for (String cmd : allowed) {
      check(Session.check(cmd) != null, "Session.check should allow: " + cmd);
    }

    String[] refused = {
        "shot /tmp/out.png", "export-data /tmp/data.zip", "import-data /tmp/data.zip",
        "network record /tmp/a.har", "network replay /tmp/a.har", "network save",
        "quit", "biometrics ../../etc", "location 95.0 10.0", "location 10.0 200.0",
        "permission grant ../etc/passwd", "camera image /etc/passwd",
        "timezone ../../etc/passwd", "timezone /America/New_York"
    };
    for (String cmd : refused) {
      check(Session.check(cmd) == null, "Session.check must refuse: " + cmd);
    }
    passed++;
  }

  // ------------------------------------------------------------------ 3. SlotPack iOS container

  private static void testSlotPackIosContainer(Path tmp) throws Exception {
    Path raw = tmp.resolve("raw-container.zip");
    writeZip(raw, Map.of(
        "Documents/state.json", "{\"user\":\"alice\"}".getBytes(StandardCharsets.UTF_8),
        "Library/Preferences/prefs.plist", "ok".getBytes(StandardCharsets.UTF_8)));
    Path packed = tmp.resolve("packed-container.zip");
    SlotPack.wrapContainer(raw, packed, "com.my-company.ios-app");
    eq("com.my-company.ios-app", SlotPack.packageOf(packed), "SlotPack.packageOf parses hyphenated iOS bundle ID");

    Path unpacked = tmp.resolve("unpacked-slot");
    SlotPack.unpack(packed, unpacked);
    eq("{\"user\":\"alice\"}", Files.readString(unpacked.resolve("Documents/state.json")), "unpacked container file matches");

    Path evil = tmp.resolve("evil-container.zip");
    writeZip(evil, Map.of("../escape.txt", "bad".getBytes(StandardCharsets.UTF_8)));
    expectThrows(() -> SlotPack.wrapContainer(evil, tmp.resolve("evil-out.zip"), "com.example.app"),
        "SlotPack.wrapContainer rejects zip-slip");
    passed++;
  }

  // ------------------------------------------------------------------ 4. StandaloneProxy

  private static void testStandaloneProxy(Path tmp) throws Exception {
    // Simple local echo HTTP server
    try (ServerSocket echoServer = new ServerSocket(0, 16, InetAddress.getLoopbackAddress())) {
      int echoPort = echoServer.getLocalPort();
      Thread serverThread = Thread.ofVirtual().start(() -> {
        while (!echoServer.isClosed()) {
          try (Socket s = echoServer.accept()) {
            InputStream in = s.getInputStream();
            ByteArrayOutputStream req = new ByteArrayOutputStream();
            byte[] buf = new byte[1024];
            s.setSoTimeout(2000);
            int n = in.read(buf);
            if (n > 0) req.write(buf, 0, n);
            String first = req.toString(StandardCharsets.ISO_8859_1).split("\r\n")[0];
            byte[] body = ("echo:" + first).getBytes(StandardCharsets.UTF_8);
            String resp = "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: " + body.length
                + "\r\nConnection: close\r\n\r\n";
            s.getOutputStream().write(resp.getBytes(StandardCharsets.ISO_8859_1));
            s.getOutputStream().write(body);
            s.getOutputStream().flush();
          } catch (IOException ignored) {
          }
        }
      });

      Path caDir = tmp.resolve("ca");
      Path har = tmp.resolve("recorded.har");
      List<String> events = new CopyOnWriteArrayList<>();

      try (StandaloneProxy proxy = StandaloneProxy.start(caDir,
          new StandaloneProxy.Options(0, "online", har, null, false, true, events::add))) {
        check(Files.isRegularFile(proxy.caCertPath()), "CA cert created");

        String r1 = sendViaHttpProxy(proxy.port(), "GET http://127.0.0.1:" + echoPort + "/hello HTTP/1.1\r\nHost: 127.0.0.1:" + echoPort + "\r\n\r\n");
        check(r1.startsWith("HTTP/1.1 200") && r1.contains("echo:GET /hello HTTP/1.1"), "proxy forwarded HTTP request: " + r1);
        eq(1, proxy.requestCount(), "proxy counted request");
        check(!events.isEmpty() && events.get(0).contains("/hello"), "proxy emitted event");

        String offReply = proxy.command("network offline");
        check(offReply.contains("offline"), "offline reply: " + offReply);
        String rOff = sendViaHttpProxy(proxy.port(), "GET http://127.0.0.1:" + echoPort + "/offline HTTP/1.1\r\nHost: 127.0.0.1:" + echoPort + "\r\n\r\n");
        check(rOff.startsWith("HTTP/1.1 503"), "offline returns 503: " + rOff);
        check(proxy.failureCount() >= 1, "offline recorded failure");

        proxy.command("network online");
        check(proxy.command("network failures").matches("\\d+ failed.*"), "network failures answers as an Android instance does: " + proxy.command("network failures"));
        String saveReply = proxy.command("network save");
        check(saveReply.contains("saved 1 entries"), "HAR saved: " + saveReply);
        check(Files.isRegularFile(har), "HAR file exists");
      }

      // Close upstream server and replay from HAR!
      echoServer.close();
      serverThread.join(1000);

      try (StandaloneProxy replayProxy = StandaloneProxy.start(caDir,
          new StandaloneProxy.Options(0, "online", null, har, false, true, null))) {
        String rHit = sendViaHttpProxy(replayProxy.port(), "GET http://127.0.0.1:" + echoPort + "/hello HTTP/1.1\r\nHost: 127.0.0.1:" + echoPort + "\r\n\r\n");
        check(rHit.startsWith("HTTP/1.1 200") && rHit.contains("X-Apksim-Replay: recorded") && rHit.contains("echo:GET /hello HTTP/1.1"),
            "HAR replay hit: " + rHit);
        String rMiss = sendViaHttpProxy(replayProxy.port(), "GET http://127.0.0.1:" + echoPort + "/missing HTTP/1.1\r\nHost: 127.0.0.1:" + echoPort + "\r\n\r\n");
        check(rMiss.startsWith("HTTP/1.1 599"), "HAR replay miss returns 599: " + rMiss);
      }

      // Default security: allowLoopback=false rejects loopback SSRF
      try (StandaloneProxy lockedProxy = StandaloneProxy.start(caDir)) {
        String rBlocked = sendViaHttpProxy(lockedProxy.port(), "GET http://127.0.0.1:" + echoPort + "/ssrf HTTP/1.1\r\nHost: 127.0.0.1:" + echoPort + "\r\n\r\n");
        check(rBlocked.startsWith("HTTP/1.1 403"), "default proxy blocks loopback SSRF: " + rBlocked);
      }
    }
    passed++;
  }

  // ------------------------------------------------------------------ 5. StandaloneProxy: bodies, framing, upgrades

  private static final int BIG = 6 << 20;

  private static byte[] ascii(String s) {
    return s.getBytes(StandardCharsets.ISO_8859_1);
  }

  /** What the scripted upstream of {@link #testProxyTransfers} answers, by path; it closes each connection after one. */
  private static void answerProxyCase(Socket s, CountDownLatch streamGate) throws Exception {
    s.setSoTimeout(5000);
    BufferedInputStream in = new BufferedInputStream(s.getInputStream());
    OutputStream out = s.getOutputStream();
    StringBuilder head = new StringBuilder();
    while (head.indexOf("\r\n\r\n") < 0) {
      int c = in.read();
      if (c < 0) return;
      head.append((char) c);
    }
    String path = head.toString().split(" ")[1];
    String lower = head.toString().toLowerCase(java.util.Locale.ROOT);
    switch (path) {
      case "/big" -> {
        out.write(ascii("HTTP/1.1 200 OK\r\nContent-Length: " + BIG + "\r\n\r\n"));
        out.write(new byte[BIG]);
      }
      case "/upload" -> {
        int length = lower.contains("content-length: ") ? Integer.parseInt(lower.split("content-length: ")[1].split("\r\n")[0]) : -1;
        String got = length < 0 ? "no length" : length + " " + in.readNBytes(length).length;
        out.write(ascii("HTTP/1.1 200 OK\r\nContent-Length: " + got.length() + "\r\n\r\n" + got));
      }
      case "/short" -> out.write(ascii("HTTP/1.1 200 OK\r\nContent-Length: 100\r\n\r\nonly this"));
      case "/unfinished" -> out.write(ascii("HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n4\r\nhalf\r\n"));
      case "/badchunk" -> out.write(ascii("HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\nzz\r\nhalf\r\n"));
      case "/chunks" -> out.write(ascii("HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n3\r\nabc\r\n2;x=y\r\nde\r\n0\r\nTrailer: t\r\n\r\n"));
      case "/head" -> out.write(ascii("HTTP/1.1 200 OK\r\nContent-Length: 1234\r\n\r\n"));
      case "/none" -> out.write(ascii("HTTP/1.1 204 No Content\r\n\r\n"));
      case "/early" -> out.write(ascii("HTTP/1.1 103 Early Hints\r\nLink: x\r\n\r\nHTTP/1.1 200 OK\r\nContent-Length: 5\r\n\r\nfinal"));
      case "/stream" -> {
        out.write(ascii("HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\n\r\ndata: one\n\n"));
        out.flush();
        streamGate.await(4, TimeUnit.SECONDS);
        out.write(ascii("data: two\n\n"));
      }
      case "/ws" -> {
        boolean asked = lower.contains("\r\nupgrade: websocket") && lower.contains("\r\nconnection: upgrade");
        out.write(ascii(asked ? "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n\r\nhi"
            : "HTTP/1.1 400 Bad Request\r\nContent-Length: 0\r\n\r\n"));
        if (asked) out.write(in.readNBytes(4));
      }
      default -> out.write(ascii("HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\n\r\n"));
    }
    out.flush();
  }

  /** What an app sees of each answer through the proxy, live and replayed. */
  private static void testProxyTransfers(Path tmp) throws Exception {
    List<String> wrong = new ArrayList<>();
    CountDownLatch streamGate = new CountDownLatch(1);
    try (ServerSocket upstream = new ServerSocket(0, 16, InetAddress.getLoopbackAddress())) {
      Thread.ofVirtual().start(() -> {
        while (!upstream.isClosed()) {
          try {
            Socket s = upstream.accept();
            Thread.ofVirtual().start(() -> {
              try (s) {
                answerProxyCase(s, streamGate);
              } catch (Exception ignored) {
                // its client went away
              }
            });
          } catch (IOException e) {
            return;
          }
        }
      });
      String at = "127.0.0.1:" + upstream.getLocalPort();
      String host = " HTTP/1.1\r\nHost: " + at + "\r\n";
      Path har = tmp.resolve("transfers.har");
      try (StandaloneProxy proxy = StandaloneProxy.start(tmp.resolve("ca"),
          new StandaloneProxy.Options(0, "online", har, null, false, true, e -> {}))) {
        String r = proxyGet(proxy, at, "/big");
        int body = r.length() - r.indexOf("\r\n\r\n") - 4;
        if (body != BIG) wrong.add("an answer of " + BIG + " bytes arrives as " + body);

        String post = "POST http://" + at + "/upload" + host;
        r = proxySend(proxy, post + "Content-Length: " + BIG + "\r\n\r\n" + "x".repeat(BIG));
        if (!r.endsWith("\r\n\r\n" + BIG + " " + BIG)) wrong.add("an upload of " + BIG + " bytes: the server got " + r.substring(r.lastIndexOf('\n') + 1));
        r = proxySend(proxy, post + "Content-Length: 0\r\n\r\n");
        if (!r.endsWith("\r\n\r\n0 0")) wrong.add("an empty POST's Content-Length is not passed on: " + r);

        try (Socket s = new Socket("127.0.0.1", proxy.port())) {
          s.setSoTimeout(3000);
          s.getOutputStream().write(ascii(post + "Expect: 100-continue\r\nContent-Length: 3\r\n\r\n"));
          r = new String(s.getInputStream().readNBytes(25), StandardCharsets.ISO_8859_1);
          s.getOutputStream().write(ascii("abc"));
          r += new String(s.getInputStream().readAllBytes(), StandardCharsets.ISO_8859_1);
          if (!r.startsWith("HTTP/1.1 100 Continue\r\n\r\nHTTP/1.1 200") || !r.endsWith("3 3")) wrong.add("Expect: 100-continue: " + r);
        } catch (IOException e) {
          wrong.add("Expect: 100-continue is never answered: " + e);
        }

        r = proxyGet(proxy, at, "/short");
        if (!r.contains("Content-Length: 100\r\n")) wrong.add("an answer cut short is passed on as whole: " + r);
        r = proxyGet(proxy, at, "/chunks");
        if (!r.contains("abc") || !r.contains("de") || r.contains("Content-Length") && !r.endsWith("abcde")) wrong.add("a chunked answer: " + r);
        for (String path : List.of("/unfinished", "/badchunk")) {
          r = proxyGet(proxy, at, path);
          if (r.isEmpty() || r.startsWith("HTTP/1.1 200") && (!r.contains("Transfer-Encoding: chunked") || r.endsWith("0\r\n\r\n"))) {
            wrong.add(path + ": an answer without its last chunk is passed on as whole, or not at all: " + r);
          }
        }
        r = proxySend(proxy, "HEAD http://" + at + "/head" + host + "\r\n");
        if (!r.contains("Content-Length: 1234\r\n")) wrong.add("HEAD loses the answer's Content-Length: " + r);
        r = proxyGet(proxy, at, "/none");
        if (r.contains("Content-Length") || r.contains("Transfer-Encoding")) wrong.add("a 204 is given a body: " + r);
        r = proxyGet(proxy, at, "/early");
        if (!r.startsWith("HTTP/1.1 200") || !r.contains("final")) wrong.add("an interim answer is taken for the final one: " + r);

        try (Socket s = new Socket("127.0.0.1", proxy.port())) {
          s.setSoTimeout(2000);
          s.getOutputStream().write(ascii("GET http://" + at + "/stream" + host + "\r\n"));
          StringBuilder seen = new StringBuilder();
          for (int c; seen.indexOf("data: one") < 0 && (c = s.getInputStream().read()) >= 0; ) seen.append((char) c);
          streamGate.countDown();
          if (!new String(s.getInputStream().readAllBytes(), StandardCharsets.ISO_8859_1).contains("data: two")) wrong.add("an event stream's second event is lost: " + seen);
        } catch (IOException e) {
          wrong.add("an event stream reaches the app only when it ends: " + e);
        }
        streamGate.countDown();

        String ws = "GET http://" + at + "/ws" + host + "Upgrade: websocket\r\nConnection: Upgrade\r\n\r\nping";
        r = proxySend(proxy, ws);
        if (!r.startsWith("HTTP/1.1 101") || !r.endsWith("\r\n\r\nhiping")) wrong.add("a WebSocket upgrade: " + r);
        r = proxySend(proxy, "CONNECT " + at + host + "\r\n" + ws.replace("http://" + at, ""));
        if (!r.contains("\r\n\r\nHTTP/1.1 101") || !r.endsWith("\r\n\r\nhiping")) wrong.add("a WebSocket without TLS, over CONNECT: " + r);
        check(proxy.command("network save").startsWith("saved"), "HAR saved");
      }
      // An exchange that was cut short is not replayed as a whole one, and a big one is replayed with all of its body.
      try (StandaloneProxy replay = StandaloneProxy.start(tmp.resolve("ca"),
          new StandaloneProxy.Options(0, "online", null, har, false, true, null))) {
        String r = proxyGet(replay, at, "/big");
        int body = r.length() - r.indexOf("\r\n\r\n") - 4;
        if (!r.startsWith("HTTP/1.1 200") || body != BIG) wrong.add("replayed, an answer of " + BIG + " bytes has " + body);
        r = proxyGet(replay, at, "/short");
        if (!r.startsWith("HTTP/1.1 599")) wrong.add("an answer cut short is replayed as whole: " + r);
      }
    }
    check(wrong.isEmpty(), "proxy transfers:\n  " + String.join("\n  ", wrong));
    passed++;
  }

  /** The answer, or why there is none: one case's failure leaves the others to run. */
  private static String proxySend(StandaloneProxy proxy, String request) {
    try {
      return sendViaHttpProxy(proxy.port(), request);
    } catch (IOException e) {
      return e.toString();
    }
  }

  private static String proxyGet(StandaloneProxy proxy, String at, String path) {
    return proxySend(proxy, "GET http://" + at + path + " HTTP/1.1\r\nHost: " + at + "\r\n\r\n");
  }

  // ------------------------------------------------------------------ 6. Live Serve + Beam + Mock Runner E2E

  private static void testServeApiAndBeamFlow(Path tmp) throws Exception {
    Path appsDir = Files.createDirectories(tmp.resolve("serve-apps"));
    Path simIpa = appsDir.resolve("LiveSim.ipa");
    writeZip(simIpa, Map.of(
        "Payload/LiveSim.app/Info.plist", xmlPlist("com.example.livesim", "LiveSim", "LiveSim", "iphonesimulator"),
        "Payload/LiveSim.app/LiveSim", thinMachO64(7, false)));
    Path encIpa = appsDir.resolve("Locked.ipa");
    writeZip(encIpa, Map.of(
        "Payload/Locked.app/Info.plist", xmlPlist("com.example.locked", "Locked", "Locked", "iphoneos"),
        "Payload/Locked.app/Locked", thinMachO64(2, true)));

    // 5a: Linux Serve WITHOUT APKSIM_IOS_RUNNER -> serverSupported=false, beamSupported=true, /api/beam/app works, WS gets beamRequired
    int port1 = freePort();
    Path state1 = Files.createDirectories(tmp.resolve("serve-state-linux"));
    Process p1 = startServeProcess(port1, state1, appsDir, null);
    try {
      waitForPort(port1);
      HttpClient http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(5)).build();
      HttpResponse<String> appsResp = http.send(
          HttpRequest.newBuilder(URI.create("http://127.0.0.1:" + port1 + "/api/apps")).GET().build(),
          HttpResponse.BodyHandlers.ofString());
      eq(200, appsResp.statusCode(), "GET /api/apps status");
      String appsBody = appsResp.body();
      boolean isMac = System.getProperty("os.name", "").toLowerCase(java.util.Locale.ROOT).contains("mac");
      check(appsBody.contains("\"platform\":\"ios\""), "/api/apps tags ios platform: " + appsBody);
      check(appsBody.contains("\"iosTarget\":\"simulator\""), "/api/apps tags simulator target");
      check(appsBody.contains("\"bundleId\":\"com.example.livesim\""), "/api/apps tags bundleId");
      if (isMac) {
        check(appsBody.contains("\"serverSupported\":true") && appsBody.contains("\"beamSupported\":true"),
            "/api/apps reports macOS serverSupported=true, beamSupported=true: " + appsBody);
      } else {
        check(appsBody.contains("\"serverSupported\":false") && appsBody.contains("\"beamSupported\":true"),
            "/api/apps reports Linux serverSupported=false, beamSupported=true: " + appsBody);
      }

      @SuppressWarnings("unchecked")
      List<Map<String, Object>> list = (List<Map<String, Object>>) Json.parse(appsBody);
      String simId = null;
      for (Map<String, Object> item : list) {
        if ("LiveSim.ipa".equals(item.get("name"))) simId = (String) item.get("id");
      }
      check(simId != null, "found LiveSim.ipa id");

      // Check /api/apps/ID/beam + BOTH /api/beam/apk and /api/beam/app download routes
      HttpResponse<String> beamMeta = http.send(
          HttpRequest.newBuilder(URI.create("http://127.0.0.1:" + port1 + "/api/apps/" + simId + "/beam")).GET().build(),
          HttpResponse.BodyHandlers.ofString());
      eq(200, beamMeta.statusCode(), "GET /api/apps/ID/beam status");
      @SuppressWarnings("unchecked")
      Map<String, Object> bm = (Map<String, Object>) Json.parse(beamMeta.body());
      String ticket = (String) bm.get("ticket");
      check(ticket != null && !ticket.isEmpty(), "beam ticket minted");

      for (String route : List.of("/api/beam/apk?ticket=", "/api/beam/app?ticket=")) {
        HttpResponse<byte[]> dl = http.send(
            HttpRequest.newBuilder(URI.create("http://127.0.0.1:" + port1 + route + ticket)).GET().build(),
            HttpResponse.BodyHandlers.ofByteArray());
        eq(200, dl.statusCode(), "GET " + route + " status");
        eq(Files.readAllBytes(simIpa).length, dl.body().length, "downloaded IPA byte length matches");
      }

      // On Linux (no local macOS runner), opening WS for an iOS app returns structured beamRequired.
      if (!isMac) {
        List<String> wsMsgs = readWsTextMessages(port1, "/ws?app=" + simId, 3);
        check(wsMsgs.stream().anyMatch(m -> m.startsWith("d ") && m.contains("\"beamRequired\":true")),
            "WS sends d beamRequired=true on Linux: " + wsMsgs);
        check(wsMsgs.stream().anyMatch(m -> m.startsWith("e ") && m.contains("\"beam-required\"")),
            "WS sends e beam-required on Linux: " + wsMsgs);
      }
    } finally {
      endServe(p1);
    }

    // 5b: Serve WITH APKSIM_IOS_RUNNER=scripts/ios_mock_runner.py -> full live session, frames, and iOS commands!
    Path mockRunner = Path.of("scripts/ios_mock_runner.py").toAbsolutePath().normalize();
    if (Files.isExecutable(mockRunner)) {
      int port2 = freePort();
      Path state2 = Files.createDirectories(tmp.resolve("serve-state-mock"));
      Process p2 = startServeProcess(port2, state2, appsDir, mockRunner.toString());
      try {
        waitForPort(port2);
        HttpClient http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(5)).build();
        HttpResponse<String> appsResp = http.send(
            HttpRequest.newBuilder(URI.create("http://127.0.0.1:" + port2 + "/api/apps")).GET().build(),
            HttpResponse.BodyHandlers.ofString());
        eq(200, appsResp.statusCode(), "mock serve GET /api/apps status");
        check(appsResp.body().contains("\"serverSupported\":true"), "mock runner sets serverSupported=true: " + appsResp.body());

        @SuppressWarnings("unchecked")
        List<Map<String, Object>> list = (List<Map<String, Object>>) Json.parse(appsResp.body());
        String simId = null;
        for (Map<String, Object> item : list) {
          if ("LiveSim.ipa".equals(item.get("name"))) simId = (String) item.get("id");
        }
        verifyMockWsSession(port2, "/ws?app=" + simId);
      } finally {
        endServe(p2);
      }
    }
    passed++;
  }

  /** Sessions of one app beside each other, a server without network, and an iOS build known as one only once downloaded. */
  private static void testServeSessionsApart(Path tmp) throws Exception {
    Path mockRunner = Path.of("scripts/ios_mock_runner.py").toAbsolutePath().normalize();
    List<String> wrong = new ArrayList<>();
    Path dir = Files.createDirectories(tmp.resolve("apart"));
    Path ipa = Files.createDirectories(dir.resolve("apps")).resolve("Two.ipa");
    writeZip(ipa, Map.of(
        "Payload/Two.app/Info.plist", xmlPlist("com.example.two", "Two", "Two", "iphonesimulator"),
        "Payload/Two.app/Two", thinMachO64(7, false)));
    Path apk = ipa.resolveSibling("Droid.apk");
    writeZip(apk, Map.of("AndroidManifest.xml", new byte[] {3, 0, 8, 0}));
    Path state = Files.createDirectories(dir.resolve("state"));
    int port = freePort();
    Process serve = startServeProcess(port, state, ipa.getParent(), mockRunner.toString(), "--no-network");
    try {
      waitForPort(port);
      String id = appId(port, "Two.ipa");
      try (Tab a = new Tab(port, "/ws?app=" + id); Tab b = new Tab(port, "/ws?app=" + id)) {
        a.until("s ");
        b.until("s ");
        Path one = slotOf(state, a), two = slotOf(state, b);
        if (one.equals(two)) wrong.add("two sessions of an app share the data in " + state.relativize(one));
        a.send("device ipad");
        String d = a.until("r device");
        if (!d.equals("r device: ok")) wrong.add("an iOS session cannot be an iPad: " + d);
        a.send("network online");
        String r = a.until("r ");
        if (!r.startsWith("r refused")) wrong.add("a tab lifts --no-network: " + r);
        a.close();
        long end = System.currentTimeMillis() + 10_000;
        while (Files.exists(one.resolve("Documents")) && System.currentTimeMillis() < end) Thread.sleep(50);
        if (Files.exists(one.resolve("Documents"))) wrong.add("an ended session's data is still there");
        if (!Files.exists(two.resolve("Documents"))) wrong.add("a session's end erases the data of another that still runs");
      }
      // An Android app keeps to Android's devices.
      try (Tab t = new Tab(port, "/ws?app=" + appId(port, "Droid.apk") + "&device=iphone")) {
        String i = t.until("i ");
        if (i.contains("\"device\":\"iphone\"")) wrong.add("an Android session is started on an iPhone: " + i);
        t.send("device ipad");
        String r = t.until("r ");
        if (!r.startsWith("r refused")) wrong.add("an Android session is turned into an iPad: " + r);
      }
    } finally {
      endServe(serve);
    }
    // A build with nothing iOS in its name or address: known as one once it has been downloaded.
    java.util.concurrent.CountDownLatch asked = new java.util.concurrent.CountDownLatch(1);
    com.sun.net.httpserver.HttpServer files = com.sun.net.httpserver.HttpServer.create(new java.net.InetSocketAddress(InetAddress.getLoopbackAddress(), 0), 0);
    files.createContext("/", x -> {
      try {
        asked.await(10, TimeUnit.SECONDS);
      } catch (InterruptedException e) {
        Thread.currentThread().interrupt();
      }
      byte[] body = Files.readAllBytes(ipa);
      x.sendResponseHeaders(200, body.length);
      try (OutputStream o = x.getResponseBody()) {
        o.write(body);
      }
    });
    files.start();
    try {
      Path list = dir.resolve("late.txt");
      Files.writeString(list, "http://127.0.0.1:" + files.getAddress().getPort() + "/builds/17 Nightly\n");
      port = freePort();
      serve = startServeProcess(port, Files.createDirectories(dir.resolve("late")), list, mockRunner.toString(), "--no-network");
      try {
        waitForPort(port);
        try (Tab t = new Tab(port, "/ws?app=" + appId(port, "Nightly"))) {
          t.until("p downloading");
          t.send("network online");
          t.send("ping");  // answered in turn: the command above has been read
          t.until("r refused: ping");
          asked.countDown();
          t.until("s ");
          t.send("network status");
          String r = t.until("r network: network: live");
          if (!r.contains("live, offline")) wrong.add("a tab lifts --no-network while the build downloads: " + r);
        }
      } finally {
        endServe(serve);
      }
      if (!System.getProperty("os.name", "").startsWith("Mac")) {
        port = freePort();
        serve = startServeProcess(port, Files.createDirectories(dir.resolve("late-linux")), list, null);
        try {
          waitForPort(port);
          List<String> said = readWsTextMessages(port, "/ws?app=" + appId(port, "Nightly"), 20);
          if (said.stream().noneMatch(m -> m.startsWith("d ") && m.contains("\"beamRequired\":true"))) {
            wrong.add("a build that turns out to be iOS's is not offered to the Mac: " + said);
          }
          // The Mac's agent runs an iOS build only under a name its owner can tell it by.
          String offer = HttpClient.newHttpClient().send(HttpRequest.newBuilder(URI.create("http://127.0.0.1:" + port + "/api/apps/"
              + appId(port, "Nightly") + "/beam")).build(), HttpResponse.BodyHandlers.ofString()).body();
          if (!offer.contains("\"name\":\"Nightly.ipa\"")) wrong.add("an iOS build goes to the Mac without saying so: " + offer);
        } finally {
          endServe(serve);
        }
      }
    } finally {
      files.stop(0);
    }
    check(wrong.isEmpty(), "sessions:\n  " + String.join("\n  ", wrong));
    passed++;
  }

  private static String appId(int port, String name) throws Exception {
    String list = HttpClient.newHttpClient().send(HttpRequest.newBuilder(URI.create("http://127.0.0.1:" + port + "/api/apps")).build(),
        HttpResponse.BodyHandlers.ofString()).body();
    for (Object o : (List<?>) Json.parse(list)) if (o instanceof Map<?, ?> m && name.equals(m.get("name"))) return (String) m.get("id");
    throw new AssertionError("no " + name + " in " + list);
  }

  /** The data slot a session's log says its runner took. */
  private static Path slotOf(Path state, Tab t) throws IOException {
    String log = Files.readString(state.resolve("serve/logs/" + t.session + ".log"));
    var m = java.util.regex.Pattern.compile("data slot (.+) pid \\d+").matcher(log);
    check(m.find(), "a data slot in " + log);
    return Path.of(m.group(1));
  }

  /** Ends a server as its owner does, so its sessions end their runners. */
  private static void endServe(Process p) throws InterruptedException {
    p.destroy();
    if (!p.waitFor(20, TimeUnit.SECONDS)) p.destroyForcibly();
  }

  /** A browser tab: a session's socket, its frames acknowledged and left aside. */
  private static final class Tab implements AutoCloseable {
    final Socket socket;
    final BufferedInputStream in;
    final List<String> said = new ArrayList<>();
    String session;

    Tab(int port, String path) throws IOException {
      socket = new Socket("127.0.0.1", port);
      socket.setSoTimeout(15_000);
      wsHandshake(socket, path);
      in = new BufferedInputStream(socket.getInputStream());
    }

    void send(String text) throws IOException {
      sendWsText(socket.getOutputStream(), text);
    }

    String until(String start) throws IOException {
      long end = System.currentTimeMillis() + 15_000;
      while (true) {
        if (System.currentTimeMillis() > end) throw new IOException("the session never said \"" + start + "\": " + said);
        WsFrame f = readWsFrame(in);
        if (f == null || f.opcode == 8) throw new IOException("the session ended before it said \"" + start + "\": " + said);
        if (f.opcode == 2) send("ack");
        if (f.opcode != 1) continue;
        String t = new String(f.payload, StandardCharsets.UTF_8);
        said.add(t);
        if (t.startsWith("i ")) session = t.split("\"id\":\"")[1].split("\"")[0];
        if (t.startsWith(start)) return t;
      }
    }

    @Override
    public void close() throws IOException {
      socket.close();
    }
  }

  private static Process startServeProcess(int port, Path state, Path appsDir, String iosRunner, String... more) throws IOException {
    String java = ProcessHandle.current().info().command().orElse("java");
    List<String> cmd = new ArrayList<>(List.of(
        java, "-Xmx256m",
        "-Dapksim.root=" + Path.of(".").toAbsolutePath().normalize(),
        "-Dapksim.state=" + state.toAbsolutePath().normalize(),
        "-cp", System.getProperty("java.class.path"),
        Serve.class.getName(),
        "--port", String.valueOf(port),
        "--apps", appsDir.toString(),
        "--allow-beam",
        "--warm", "off",
        "--warm-standby", "0"));
    cmd.addAll(List.of(more));
    ProcessBuilder pb = new ProcessBuilder(cmd).redirectErrorStream(true);
    pb.environment().remove("APKSIM_IOS_RUNNER");
    if (iosRunner != null) pb.environment().put("APKSIM_IOS_RUNNER", iosRunner);
    Process p = pb.start();
    Thread.ofVirtual().start(() -> {
      try {
        p.getInputStream().readAllBytes();
      } catch (IOException ignored) {
      }
    });
    return p;
  }

  private static void waitForPort(int port) throws Exception {
    long deadline = System.currentTimeMillis() + 15_000;
    while (System.currentTimeMillis() < deadline) {
      try (Socket s = new Socket("127.0.0.1", port)) {
        return;
      } catch (IOException e) {
        Thread.sleep(100);
      }
    }
    throw new IOException("Serve did not open port " + port + " in time");
  }

  private static int freePort() throws IOException {
    try (ServerSocket s = new ServerSocket(0, 1, InetAddress.getLoopbackAddress())) {
      return s.getLocalPort();
    }
  }

  private static List<String> readWsTextMessages(int port, String path, int maxMessages) throws Exception {
    List<String> out = new ArrayList<>();
    try (Socket s = new Socket("127.0.0.1", port)) {
      s.setSoTimeout(10_000);
      wsHandshake(s, path);
      BufferedInputStream in = new BufferedInputStream(s.getInputStream());
      for (int i = 0; i < maxMessages; i++) {
        WsFrame f = readWsFrame(in);
        if (f == null || f.opcode == 8) break;
        if (f.opcode == 1) out.add(new String(f.payload, StandardCharsets.UTF_8));
      }
    }
    return out;
  }

  private static void verifyMockWsSession(int port, String path) throws Exception {
    try (Socket s = new Socket("127.0.0.1", port)) {
      s.setSoTimeout(15_000);
      wsHandshake(s, path);
      BufferedInputStream in = new BufferedInputStream(s.getInputStream());
      OutputStream out = s.getOutputStream();
      boolean gotInfo = false;
      boolean gotBinaryFrame = false;
      boolean gotBioReply = false;
      boolean sentBio = false;
      long deadline = System.currentTimeMillis() + 15_000;
      while (System.currentTimeMillis() < deadline && !(gotInfo && gotBinaryFrame && gotBioReply)) {
        WsFrame f = readWsFrame(in);
        if (f == null || f.opcode == 8) break;
        if (f.opcode == 1) {
          String txt = new String(f.payload, StandardCharsets.UTF_8);
          if (txt.startsWith("i ") && txt.contains("\"platform\":\"ios\"")) gotInfo = true;
          if (txt.startsWith("r biometrics:")) gotBioReply = true;
        } else if (f.opcode == 2 && f.payload.length > 24) {
          gotBinaryFrame = true;
          sendWsText(out, "ack");
          if (!sentBio) {
            sentBio = true;
            sendWsText(out, "biometrics match");
          }
        }
      }
      check(gotInfo, "mock WS received i message with platform=ios");
      check(gotBinaryFrame, "mock WS received binary frame from ios_mock_runner.py");
      check(gotBioReply, "mock WS received biometrics reply from ios_mock_runner.py");
    }
  }

  private record WsFrame(int opcode, byte[] payload) {}

  private static void wsHandshake(Socket s, String path) throws IOException {
    byte[] keyBytes = new byte[16];
    new SecureRandom().nextBytes(keyBytes);
    String key = Base64.getEncoder().encodeToString(keyBytes);
    String req = "GET " + path + " HTTP/1.1\r\nHost: 127.0.0.1:" + s.getPort()
        + "\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: " + key
        + "\r\nSec-WebSocket-Version: 13\r\n\r\n";
    s.getOutputStream().write(req.getBytes(StandardCharsets.ISO_8859_1));
    s.getOutputStream().flush();
    InputStream in = s.getInputStream();
    ByteArrayOutputStream head = new ByteArrayOutputStream();
    int prev = 0, cur;
    int match = 0;
    while ((cur = in.read()) != -1) {
      head.write(cur);
      if ((match == 0 && cur == '\r') || (match == 1 && cur == '\n') || (match == 2 && cur == '\r') || (match == 3 && cur == '\n')) {
        match++;
        if (match == 4) break;
      } else {
        match = cur == '\r' ? 1 : 0;
      }
      prev = cur;
    }
    String resp = head.toString(StandardCharsets.ISO_8859_1);
    if (!resp.startsWith("HTTP/1.1 101")) throw new IOException("WS upgrade failed: " + resp);
  }

  private static WsFrame readWsFrame(InputStream in) throws IOException {
    int b0 = in.read();
    if (b0 < 0) return null;
    int b1 = in.read();
    if (b1 < 0) return null;
    int opcode = b0 & 0x0f;
    long len = b1 & 0x7f;
    if (len == 126) {
      len = ((in.read() & 0xff) << 8) | (in.read() & 0xff);
    } else if (len == 127) {
      len = 0;
      for (int i = 0; i < 8; i++) len = (len << 8) | (in.read() & 0xffL);
    }
    byte[] payload = in.readNBytes((int) len);
    return new WsFrame(opcode, payload);
  }

  private static void sendWsText(OutputStream out, String text) throws IOException {
    byte[] data = text.getBytes(StandardCharsets.UTF_8);
    byte[] mask = new byte[] {1, 2, 3, 4};
    ByteArrayOutputStream f = new ByteArrayOutputStream();
    f.write(0x81);
    if (data.length < 126) f.write(0x80 | data.length);
    else {
      f.write(0x80 | 126);
      f.write((data.length >>> 8) & 0xff);
      f.write(data.length & 0xff);
    }
    f.write(mask);
    for (int i = 0; i < data.length; i++) f.write(data[i] ^ mask[i & 3]);
    out.write(f.toByteArray());
    out.flush();
  }

  private static String sendViaHttpProxy(int proxyPort, String rawRequest) throws IOException {
    try (Socket s = new Socket("127.0.0.1", proxyPort)) {
      s.setSoTimeout(5000);
      s.getOutputStream().write(rawRequest.getBytes(StandardCharsets.ISO_8859_1));
      s.getOutputStream().flush();
      return new String(s.getInputStream().readAllBytes(), StandardCharsets.ISO_8859_1);
    }
  }

  // ------------------------------------------------------------------ Fixture helpers

  private static byte[] xmlPlist(String bundleId, String name, String exec, String dtPlatform) {
    return ("""
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict>
          <key>CFBundleIdentifier</key><string>%s</string>
          <key>CFBundleDisplayName</key><string>%s</string>
          <key>CFBundleExecutable</key><string>%s</string>
          <key>DTPlatformName</key><string>%s</string>
        </dict></plist>
        """).formatted(bundleId, name, exec, dtPlatform).getBytes(StandardCharsets.UTF_8);
  }

  private static byte[] thinMachO64(int platform, boolean encrypted) {
    ByteBuffer bb = ByteBuffer.allocate(32 + 24 + 24).order(ByteOrder.LITTLE_ENDIAN);
    bb.putInt(0xfeedfacf);
    bb.putInt(0x0100000c);
    bb.putInt(0);
    bb.putInt(2);
    bb.putInt(2);
    bb.putInt(48);
    bb.putInt(0);
    bb.putInt(0);
    // LC_BUILD_VERSION
    bb.putInt(0x32);
    bb.putInt(24);
    bb.putInt(platform);
    bb.putInt(0x00100000);
    bb.putInt(0x00110000);
    bb.putInt(0);
    // LC_ENCRYPTION_INFO_64
    bb.putInt(0x2c);
    bb.putInt(24);
    bb.putInt(0x4000);
    bb.putInt(0x8000);
    bb.putInt(encrypted ? 1 : 0);
    bb.putInt(0);
    return bb.array();
  }

  private static void writeZip(Path path, Map<String, byte[]> entries) throws IOException {
    try (ZipOutputStream z = new ZipOutputStream(Files.newOutputStream(path))) {
      for (var e : entries.entrySet()) {
        z.putNextEntry(new ZipEntry(e.getKey()));
        z.write(e.getValue());
        z.closeEntry();
      }
    }
  }

  @FunctionalInterface
  private interface ThrowingRunnable {
    void run() throws Exception;
  }

  private static void expectThrows(ThrowingRunnable r, String label) {
    try {
      r.run();
    } catch (Exception e) {
      return;
    }
    throw new AssertionError("expected exception: " + label);
  }

  private static void check(boolean cond, String label) {
    if (!cond) throw new AssertionError("assertion failed: " + label);
  }

  private static void eq(Object want, Object got, String label) {
    if (!java.util.Objects.equals(want, got)) {
      throw new AssertionError(label + ": expected=" + want + " got=" + got);
    }
  }

  private static void deleteRec(Path dir) throws IOException {
    if (!Files.exists(dir)) return;
    try (var s = Files.walk(dir)) {
      for (Path p : s.sorted(java.util.Comparator.reverseOrder()).toList()) Files.deleteIfExists(p);
    }
  }
}
