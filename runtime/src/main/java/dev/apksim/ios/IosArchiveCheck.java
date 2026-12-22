package dev.apksim.ios;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.zip.ZipEntry;
import java.util.zip.ZipOutputStream;

/**
 * Self-contained unit checks for {@link IosArchive}: XML and binary ({@code bplist00}) plists,
 * thin 64-bit / FAT / FAT64 Mach-O headers, simulator vs device classification, FairPlay encryption
 * detection, {@code .ipa} / {@code .app.zip} / {@code .app} directory layouts, XXE safety, and
 * zip-slip rejection.
 */
public final class IosArchiveCheck {
  private static int passed;

  public static void main(String[] args) throws Exception {
    Path tmp = Files.createTempDirectory("apksim-ios-archive-check-");
    try {
      testSimulatorAppZipXml(tmp);
      testDeviceIpaBinaryPlist(tmp);
      testEncryptedDeviceIpa(tmp);
      testUniversalFatMachO(tmp);
      testUniversalFat64MachO(tmp);
      testAppDirectory(tmp);
      testLegacyVersionMinIphoneOs(tmp);
      testZipSlipRejected(tmp);
      testXmlDtdAndXxeSafe(tmp);
      testExtractSafe(tmp);
      testIsIosDetection(tmp);
      System.out.println("IosArchiveCheck: all " + passed + " checks passed");
    } finally {
      deleteRec(tmp);
    }
  }

  private static void testSimulatorAppZipXml(Path tmp) throws Exception {
    byte[] plist = xmlPlist("com.example.simapp", "SimApp", "1.2.3", "42", "SimApp", "16.0", "iphonesimulator", List.of(1, 2));
    byte[] macho = buildThinMachO64(0x0100000c, 0, 7 /* PLATFORM_IOSSIMULATOR */, false, false);
    Path zip = tmp.resolve("SimApp.app.zip");
    writeZip(zip, Map.of(
        "SimApp.app/Info.plist", plist,
        "SimApp.app/SimApp", macho));

    IosArchive.Info info = IosArchive.inspect(zip);
    eq("com.example.simapp", info.bundleId(), "sim bundleId");
    eq("SimApp", info.displayName(), "sim displayName");
    eq("1.2.3", info.shortVersion(), "sim shortVersion");
    eq("42", info.bundleVersion(), "sim bundleVersion");
    eq("SimApp", info.executable(), "sim executable");
    eq("16.0", info.minimumOsVersion(), "sim minOs");
    eq("iphonesimulator", info.dtPlatformName(), "sim dtPlatform");
    eq(List.of(1, 2), info.deviceFamilies(), "sim deviceFamilies");
    eq(List.of("arm64"), info.architectures(), "sim archs");
    eq("simulator", info.iosTarget(), "sim target");
    eq(false, info.encrypted(), "sim encrypted");
    eq("coresim", info.recommendedBackend(), "sim backend");
    passed++;
  }

  private static void testDeviceIpaBinaryPlist(Path tmp) throws Exception {
    Map<String, Object> dict = new LinkedHashMap<>();
    dict.put("CFBundleIdentifier", "com.example.deviceapp");
    dict.put("CFBundleDisplayName", "Device App");
    dict.put("CFBundleName", "DeviceApp");
    dict.put("CFBundleShortVersionString", "2.0");
    dict.put("CFBundleVersion", "100");
    dict.put("CFBundleExecutable", "DeviceApp");
    dict.put("MinimumOSVersion", "15.0");
    dict.put("DTPlatformName", "iphoneos");
    dict.put("UIDeviceFamily", List.of(1L));
    byte[] bplist = encodeBinaryPlist(dict);
    byte[] macho = buildThinMachO64(0x0100000c, 0, 2 /* PLATFORM_IOS */, true, false);
    Path ipa = tmp.resolve("DeviceApp.ipa");
    writeZip(ipa, Map.of(
        "Payload/DeviceApp.app/Info.plist", bplist,
        "Payload/DeviceApp.app/DeviceApp", macho));

    IosArchive.Info info = IosArchive.inspect(ipa);
    eq("com.example.deviceapp", info.bundleId(), "device bundleId");
    eq("Device App", info.displayName(), "device displayName");
    eq("2.0", info.shortVersion(), "device shortVersion");
    eq("100", info.bundleVersion(), "device bundleVersion");
    eq("DeviceApp", info.executable(), "device executable");
    eq("15.0", info.minimumOsVersion(), "device minOs");
    eq("iphoneos", info.dtPlatformName(), "device dtPlatform");
    eq(List.of(1), info.deviceFamilies(), "device families");
    eq(List.of("arm64"), info.architectures(), "device archs");
    eq("device", info.iosTarget(), "device target");
    eq(false, info.encrypted(), "device unencrypted");
    eq("uikitmac", info.recommendedBackend(), "device backend");
    passed++;
  }

  private static void testEncryptedDeviceIpa(Path tmp) throws Exception {
    byte[] plist = xmlPlist("com.example.appstore", "StoreApp", "3.1", "99", "StoreApp", "17.0", "iphoneos", List.of(1));
    byte[] macho = buildThinMachO64(0x0100000c, 0, 2 /* PLATFORM_IOS */, true, true);
    Path ipa = tmp.resolve("StoreApp.ipa");
    writeZip(ipa, Map.of(
        "Payload/StoreApp.app/Info.plist", plist,
        "Payload/StoreApp.app/StoreApp", macho));

    IosArchive.Info info = IosArchive.inspect(ipa);
    eq("device", info.iosTarget(), "encrypted target");
    eq(true, info.encrypted(), "encrypted flag");
    eq("unsupported", info.recommendedBackend(), "encrypted backend");
    check(info.supportReason().contains("FairPlay"), "encrypted reason mentions FairPlay");
    passed++;
  }

  private static void testUniversalFatMachO(Path tmp) throws Exception {
    byte[] plist = xmlPlist("com.example.universal", "UniSim", "1.0", "1", "UniSim", "16.0", "iphonesimulator", List.of(1, 2));
    byte[] armSlice = buildThinMachO64(0x0100000c, 0, 7, false, false);
    byte[] x86Slice = buildThinMachO64(0x01000007, 3, 7, false, false);
    byte[] fat = buildFatMachO(false,
        new int[] {0x0100000c, 0x01000007},
        new int[] {0, 3},
        new byte[][] {armSlice, x86Slice});
    Path ipa = tmp.resolve("UniSim.ipa");
    writeZip(ipa, Map.of(
        "Payload/UniSim.app/Info.plist", plist,
        "Payload/UniSim.app/UniSim", fat));

    IosArchive.Info info = IosArchive.inspect(ipa);
    eq(List.of("arm64", "x86_64"), info.architectures(), "fat archs");
    eq("simulator", info.iosTarget(), "fat target");
    eq(false, info.encrypted(), "fat encrypted");
    eq("coresim", info.recommendedBackend(), "fat backend");
    passed++;
  }

  private static void testUniversalFat64MachO(Path tmp) throws Exception {
    byte[] plist = xmlPlist("com.example.fat64", "Fat64App", "1.0", "1", "Fat64App", "17.0", "iphoneos", List.of(1));
    byte[] arm64 = buildThinMachO64(0x0100000c, 0, 2, true, false);
    byte[] arm64e = buildThinMachO64(0x0100000c, 2, 2, true, true);
    byte[] fat64 = buildFatMachO(true,
        new int[] {0x0100000c, 0x0100000c},
        new int[] {0, 2},
        new byte[][] {arm64, arm64e});
    Path ipa = tmp.resolve("Fat64App.ipa");
    writeZip(ipa, Map.of(
        "Payload/Fat64App.app/Info.plist", plist,
        "Payload/Fat64App.app/Fat64App", fat64));

    IosArchive.Info info = IosArchive.inspect(ipa);
    eq(List.of("arm64", "arm64e"), info.architectures(), "fat64 archs");
    eq("device", info.iosTarget(), "fat64 target");
    eq(true, info.encrypted(), "fat64 encrypted propagates from slice");
    eq("unsupported", info.recommendedBackend(), "fat64 encrypted backend");
    passed++;
  }

  private static void testAppDirectory(Path tmp) throws Exception {
    Path appDir = tmp.resolve("Direct.app");
    Files.createDirectories(appDir);
    Files.write(appDir.resolve("Info.plist"),
        xmlPlist("com.example.dir", "DirApp", "0.9", "9", "DirApp", "15.0", "iphonesimulator", List.of(1)));
    Files.write(appDir.resolve("DirApp"),
        buildThinMachO64(0x0100000c, 0, 7, false, false));

    IosArchive.Info info = IosArchive.inspect(appDir);
    eq("com.example.dir", info.bundleId(), "dir bundleId");
    eq("simulator", info.iosTarget(), "dir target");
    eq("coresim", info.recommendedBackend(), "dir backend");
    passed++;
  }

  private static void testLegacyVersionMinIphoneOs(Path tmp) throws Exception {
    // Legacy LC_VERSION_MIN_IPHONEOS (0x25) with x86_64 -> simulator; with arm64 -> device.
    byte[] x86Macho = buildThinMachO64LegacyVersionMin(0x01000007);
    IosArchive.MachOInfo simM = IosArchive.parseMachO(x86Macho);
    check(simM.targets().contains("simulator"), "legacy x86_64 is simulator");

    byte[] armMacho = buildThinMachO64LegacyVersionMin(0x0100000c);
    IosArchive.MachOInfo devM = IosArchive.parseMachO(armMacho);
    check(devM.targets().contains("device"), "legacy arm64 is device");
    passed++;
  }

  private static void testZipSlipRejected(Path tmp) throws Exception {
    byte[] plist = xmlPlist("com.example.bad", "Bad", "1.0", "1", "Bad", "15.0", "iphonesimulator", List.of(1));
    Path traversal = tmp.resolve("traversal.ipa");
    writeZip(traversal, Map.of(
        "Payload/Bad.app/Info.plist", plist,
        "Payload/../../evil.txt", "boom".getBytes(StandardCharsets.UTF_8)));
    expectThrows(() -> IosArchive.inspect(traversal), "zip-slip .. rejected");

    Path absZip = tmp.resolve("abs.ipa");
    writeZip(absZip, Map.of(
        "Payload/Bad.app/Info.plist", plist,
        "/etc/passwd", "root".getBytes(StandardCharsets.UTF_8)));
    expectThrows(() -> IosArchive.inspect(absZip), "absolute zip path rejected");

    Path backslashZip = tmp.resolve("backslash.ipa");
    writeZip(backslashZip, Map.of(
        "Payload/Bad.app/Info.plist", plist,
        "Payload\\..\\evil", "x".getBytes(StandardCharsets.UTF_8)));
    expectThrows(() -> IosArchive.inspect(backslashZip), "backslash zip path rejected");
    passed++;
  }

  private static void testXmlDtdAndXxeSafe(Path tmp) throws Exception {
    String xxe = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd" [
          <!ENTITY secret SYSTEM "file:///etc/hostname">
        ]>
        <plist version="1.0"><dict>
          <key>CFBundleIdentifier</key><string>com.example.xxe</string>
          <key>CFBundleDisplayName</key><string>&secret;</string>
        </dict></plist>
        """;
    // Must not resolve external entity (either fails cleanly or leaves displayName empty).
    try {
      Map<String, Object> parsed = IosArchive.parsePlist(xxe.getBytes(StandardCharsets.UTF_8));
      String dn = String.valueOf(parsed.getOrDefault("CFBundleDisplayName", ""));
      check(dn.isEmpty() || !dn.equals(Files.readString(Path.of("/etc/hostname")).strip()),
          "XXE must not leak /etc/hostname");
    } catch (IOException expectedOrRejected) {
      // rejecting XXE is also safe
    }
    passed++;
  }

  private static void testExtractSafe(Path tmp) throws Exception {
    byte[] plist = xmlPlist("com.example.ok", "Ok", "1.0", "1", "Ok", "15.0", "iphonesimulator", List.of(1));
    Path good = tmp.resolve("good.app.zip");
    writeZip(good, Map.of("Ok.app/Info.plist", plist));
    Path dest = tmp.resolve("extracted");
    IosArchive.extractSafe(good, dest);
    check(Files.isRegularFile(dest.resolve("Ok.app/Info.plist")), "good zip extracted");

    Path bad = tmp.resolve("bad-extract.zip");
    writeZip(bad, Map.of("../escape.txt", "x".getBytes(StandardCharsets.UTF_8)));
    expectThrows(() -> IosArchive.extractSafe(bad, tmp.resolve("extracted-bad")), "extractSafe rejects traversal");
    passed++;
  }

  private static void testIsIosDetection(Path tmp) throws Exception {
    check(IosArchive.isIosName("App.ipa"), ".ipa detected");
    check(IosArchive.isIosName("App.APP.ZIP"), ".app.zip case-insensitive");
    check(IosArchive.isIosName("Runner.app"), ".app detected");
    check(!IosArchive.isIosName("app-debug.apk"), ".apk not iOS");

    Path apkLike = tmp.resolve("fake.apk");
    writeZip(apkLike, Map.of("AndroidManifest.xml", new byte[] {1, 2, 3}));
    check(!IosArchive.isIosZip(apkLike), "APK zip is not iOS zip");

    Path ipaNamedAsApk = tmp.resolve("content.apk");
    writeZip(ipaNamedAsApk, Map.of("Payload/Demo.app/Info.plist",
        xmlPlist("com.example.demo", "Demo", "1.0", "1", "Demo", "16.0", "iphonesimulator", List.of(1))));
    check(IosArchive.isIosZip(ipaNamedAsApk), "content-addressed IPA zip detected as iOS");
    passed++;
  }

  // ------------------------------------------------------------------ Fixture builders

  private static byte[] xmlPlist(String bundleId, String name, String shortVer, String ver, String exec,
      String minOs, String dtPlatform, List<Integer> families) {
    StringBuilder fam = new StringBuilder();
    for (int f : families) fam.append("<integer>").append(f).append("</integer>");
    String xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
          <key>CFBundleIdentifier</key><string>%s</string>
          <key>CFBundleDisplayName</key><string>%s</string>
          <key>CFBundleShortVersionString</key><string>%s</string>
          <key>CFBundleVersion</key><string>%s</string>
          <key>CFBundleExecutable</key><string>%s</string>
          <key>MinimumOSVersion</key><string>%s</string>
          <key>DTPlatformName</key><string>%s</string>
          <key>UIDeviceFamily</key><array>%s</array>
        </dict>
        </plist>
        """.formatted(bundleId, name, shortVer, ver, exec, minOs, dtPlatform, fam);
    return xml.getBytes(StandardCharsets.UTF_8);
  }

  private static byte[] buildThinMachO64(int cputype, int cpusubtype, int platform, boolean withEncCmd, boolean encrypted) {
    int ncmds = withEncCmd ? 2 : 1;
    int sizeofcmds = 24 + (withEncCmd ? 24 : 0);
    ByteBuffer bb = ByteBuffer.allocate(32 + sizeofcmds).order(ByteOrder.LITTLE_ENDIAN);
    // mach_header_64 (32 bytes)
    bb.putInt(0xfeedfacf); // MH_MAGIC_64 in little endian -> bytes CF FA ED FE
    bb.putInt(cputype);
    bb.putInt(cpusubtype);
    bb.putInt(2); // MH_EXECUTE
    bb.putInt(ncmds);
    bb.putInt(sizeofcmds);
    bb.putInt(0); // flags
    bb.putInt(0); // reserved
    // LC_BUILD_VERSION (24 bytes)
    bb.putInt(0x32);
    bb.putInt(24);
    bb.putInt(platform);
    bb.putInt(0x00100000); // minos 16.0.0
    bb.putInt(0x00110000); // sdk 17.0.0
    bb.putInt(0); // ntools
    if (withEncCmd) {
      // LC_ENCRYPTION_INFO_64 (24 bytes)
      bb.putInt(0x2c);
      bb.putInt(24);
      bb.putInt(0x4000); // cryptoff
      bb.putInt(0x8000); // cryptsize
      bb.putInt(encrypted ? 1 : 0); // cryptid
      bb.putInt(0); // pad
    }
    return bb.array();
  }

  private static byte[] buildThinMachO64LegacyVersionMin(int cputype) {
    ByteBuffer bb = ByteBuffer.allocate(32 + 16).order(ByteOrder.LITTLE_ENDIAN);
    bb.putInt(0xfeedfacf);
    bb.putInt(cputype);
    bb.putInt(0);
    bb.putInt(2);
    bb.putInt(1);
    bb.putInt(16);
    bb.putInt(0);
    bb.putInt(0);
    // LC_VERSION_MIN_IPHONEOS (16 bytes)
    bb.putInt(0x25);
    bb.putInt(16);
    bb.putInt(0x000c0000);
    bb.putInt(0x000c0000);
    return bb.array();
  }

  private static byte[] buildFatMachO(boolean fat64, int[] cputypes, int[] subtypes, byte[][] slices) throws IOException {
    int entrySize = fat64 ? 32 : 20;
    int headerLen = 8 + cputypes.length * entrySize;
    int firstOffset = ((headerLen + 4095) / 4096) * 4096;
    int[] offsets = new int[slices.length];
    int cursor = firstOffset;
    for (int i = 0; i < slices.length; i++) {
      offsets[i] = cursor;
      cursor += ((slices[i].length + 4095) / 4096) * 4096;
    }
    ByteBuffer bb = ByteBuffer.allocate(cursor).order(ByteOrder.BIG_ENDIAN);
    bb.putInt(fat64 ? 0xcafebabf : 0xcafebabe);
    bb.putInt(slices.length);
    for (int i = 0; i < slices.length; i++) {
      bb.putInt(cputypes[i]);
      bb.putInt(subtypes[i]);
      if (fat64) {
        bb.putLong(offsets[i]);
        bb.putLong(slices[i].length);
        bb.putInt(12);
        bb.putInt(0);
      } else {
        bb.putInt(offsets[i]);
        bb.putInt(slices[i].length);
        bb.putInt(12);
      }
    }
    for (int i = 0; i < slices.length; i++) {
      bb.position(offsets[i]);
      bb.put(slices[i]);
    }
    return bb.array();
  }

  /** Minimal bplist00 encoder for test fixtures (supports Map, List, String, Long, Boolean). */
  private static byte[] encodeBinaryPlist(Map<String, Object> root) throws IOException {
    List<Object> objects = new ArrayList<>();
    collectObjects(root, objects);
    int n = objects.size();
    int refSize = n < 256 ? 1 : 2;

    ByteArrayOutputStream out = new ByteArrayOutputStream();
    out.write("bplist00".getBytes(StandardCharsets.US_ASCII));
    int[] offsets = new int[n];
    for (int i = 0; i < n; i++) {
      offsets[i] = out.size();
      writeBplistObject(out, objects.get(i), objects, refSize);
    }
    int offsetTableOffset = out.size();
    int offsetSize = offsetTableOffset < 256 ? 1 : 2;
    for (int off : offsets) writeBeInt(out, off, offsetSize);

    // 32-byte trailer
    out.write(new byte[6]);
    out.write(offsetSize);
    out.write(refSize);
    writeBeLong(out, n);
    writeBeLong(out, 0); // topObject = 0
    writeBeLong(out, offsetTableOffset);
    return out.toByteArray();
  }

  private static int collectObjects(Object obj, List<Object> out) {
    int idx = out.size();
    out.add(obj);
    if (obj instanceof Map<?, ?> map) {
      for (Object k : map.keySet()) collectObjects(k, out);
      for (Object v : map.values()) collectObjects(v, out);
    } else if (obj instanceof List<?> list) {
      for (Object v : list) collectObjects(v, out);
    }
    return idx;
  }

  private static void writeBplistObject(ByteArrayOutputStream out, Object obj, List<Object> pool, int refSize) throws IOException {
    if (obj instanceof String s) {
      byte[] b = s.getBytes(StandardCharsets.US_ASCII);
      writeTypeAndLen(out, 0x5, b.length);
      out.write(b);
    } else if (obj instanceof Long v) {
      if (v >= 0 && v < 256) {
        out.write(0x10);
        out.write(v.intValue());
      } else {
        out.write(0x13);
        writeBeLong(out, v);
      }
    } else if (obj instanceof Boolean b) {
      out.write(b ? 0x09 : 0x08);
    } else if (obj instanceof List<?> list) {
      writeTypeAndLen(out, 0xa, list.size());
      for (Object item : list) writeBeInt(out, indexOfIdentity(pool, item), refSize);
    } else if (obj instanceof Map<?, ?> map) {
      writeTypeAndLen(out, 0xd, map.size());
      for (Object k : map.keySet()) writeBeInt(out, indexOfIdentity(pool, k), refSize);
      for (Object v : map.values()) writeBeInt(out, indexOfIdentity(pool, v), refSize);
    } else {
      throw new IOException("unsupported test plist object: " + obj);
    }
  }

  private static int indexOfIdentity(List<Object> pool, Object target) {
    for (int i = 0; i < pool.size(); i++) if (pool.get(i) == target) return i;
    throw new IllegalStateException("object not in pool");
  }

  private static void writeTypeAndLen(ByteArrayOutputStream out, int type, int len) {
    if (len < 15) {
      out.write((type << 4) | len);
    } else {
      out.write((type << 4) | 0x0f);
      if (len < 256) {
        out.write(0x10);
        out.write(len);
      } else {
        out.write(0x11);
        out.write((len >>> 8) & 0xff);
        out.write(len & 0xff);
      }
    }
  }

  private static void writeBeInt(ByteArrayOutputStream out, int v, int size) {
    for (int i = size - 1; i >= 0; i--) out.write((v >>> (i * 8)) & 0xff);
  }

  private static void writeBeLong(ByteArrayOutputStream out, long v) {
    for (int i = 7; i >= 0; i--) out.write((int) ((v >>> (i * 8)) & 0xff));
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
