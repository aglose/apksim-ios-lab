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
      testHostileBundles(tmp);
      testOtherPlatforms(tmp);
      testLargeUniversal(tmp);
      testUnsoundBundles(tmp);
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

  /** Builds made to break the parser: each is an IOException (what callers catch), at once, or read as far as it is sound. */
  private static void testHostileBundles(Path tmp) throws Exception {
    List<String> wrong = new ArrayList<>();
    // Arrays that hold themselves, and 30 levels of arrays that each hold the next one eight times: 8^30 values.
    refused(wrong, "a plist array in itself", () -> IosArchive.parsePlist(rawBplist(List.of(dictOfOne(), key(), array(2, 2)))));
    List<byte[]> doubling = new ArrayList<>(List.of(dictOfOne(), key()));
    for (int i = 2; i < 32; i++) doubling.add(array(i + 1, i + 1, i + 1, i + 1, i + 1, i + 1, i + 1, i + 1));
    doubling.add(key());
    settles(wrong, "shared plist arrays", () -> IosArchive.parsePlist(rawBplist(doubling)));
    // The same 8^30 values as a dictionary's key.
    List<byte[]> keyed = new ArrayList<>(doubling);
    keyed.set(0, new byte[] {(byte) 0xd1, 2, 1});
    settles(wrong, "a plist array for a key", () -> IosArchive.parsePlist(rawBplist(keyed)));
    refused(wrong, "plist strings over one another", () -> IosArchive.parsePlist(overlappingStrings()));
    byte[] table = rawBplist(List.of(dictOfOne(), key(), key()));
    ByteBuffer.wrap(table).putLong(table.length - 8, Long.MAX_VALUE);
    refused(wrong, "a plist offset table past the end", () -> IosArchive.parsePlist(table));
    refused(wrong, "deeply nested XML", () -> IosArchive.parsePlist(("<plist><dict><key>a</key><string>" + "<a>".repeat(200_000)
        + "</a>".repeat(200_000) + "</string></dict></plist>").getBytes(StandardCharsets.UTF_8)));

    byte[] macho = buildThinMachO64(0x0100000c, 0, 2, true, true);
    ByteBuffer sizes = ByteBuffer.wrap(macho).order(ByteOrder.LITTLE_ENDIAN);
    sizes.putInt(20, Integer.MAX_VALUE);  // sizeofcmds
    settles(wrong, "Mach-O commands said to be 2 GB", () -> check(IosArchive.parseMachO(macho).encrypted(), "still read"));
    byte[] command = macho.clone();
    ByteBuffer.wrap(command).order(ByteOrder.LITTLE_ENDIAN).putInt(20, 48).putInt(36, Integer.MAX_VALUE);  // cmdsize
    settles(wrong, "a Mach-O command said to be 2 GB", () -> IosArchive.parseMachO(command));
    byte[] fat = buildFatMachO(false, new int[] {0x0100000c}, new int[] {0}, new byte[][] {buildThinMachO64(0x0100000c, 0, 2, false, false)});
    ByteBuffer.wrap(fat).putInt(16, 0xfffffff0);  // the slice's offset
    refused(wrong, "a FAT slice past the end", () -> IosArchive.parseMachO(fat));

    // Any byte changed anywhere: an answer or an IOException.
    java.util.Random random = new java.util.Random(7);
    Map<String, Object> dict = new LinkedHashMap<>();
    dict.put("CFBundleIdentifier", "com.example.fuzz");
    dict.put("UIDeviceFamily", List.of(1L, 2L));
    byte[] bplist = encodeBinaryPlist(dict);
    byte[] thin = buildThinMachO64(0x0100000c, 0, 2, true, false);
    byte[] fat64 = java.util.Arrays.copyOf(buildFatMachO(true, new int[] {0x0100000c, 0x01000007}, new int[] {0, 3}, new byte[][] {thin, thin}), 8300);
    for (int i = 0; i < 60_000 && wrong.isEmpty(); i++) {
      byte[] b = List.of(bplist, thin, fat64).get(i % 3).clone();
      for (int n = 1 + random.nextInt(4); n > 0; n--) b[random.nextInt(i % 3 == 2 && n > 1 ? 80 : b.length)] = (byte) random.nextInt(256);
      try {
        if (i % 3 == 0) IosArchive.parsePlist(b);
        else IosArchive.parseMachO(b);
      } catch (IOException expected) {
        // said as such
      } catch (RuntimeException | StackOverflowError e) {
        wrong.add("changed bytes: " + e);
      }
    }
    check(wrong.isEmpty(), "hostile bundles:\n  " + String.join("\n  ", wrong));
    passed++;
  }

  /** What runs only on another device of Apple's is not offered to a backend that runs iPhone apps. */
  private static void testOtherPlatforms(Path tmp) throws Exception {
    for (var e : Map.of(3, "appletvos", 8, "appletvsimulator", 4, "watchos", 9, "watchsimulator", 11, "xros", 12, "xrsimulator").entrySet()) {
      Path ipa = tmp.resolve("other-" + e.getKey() + ".ipa");
      writeZip(ipa, Map.of(
          "Payload/Tv.app/Info.plist", xmlPlist("com.example.tv", "Tv", "1.0", "1", "Tv", "17.0", e.getValue(), List.of(3)),
          "Payload/Tv.app/Tv", buildThinMachO64(0x0100000c, 0, e.getKey(), false, false)));
      eq("unsupported", IosArchive.inspect(ipa).recommendedBackend(), e.getValue() + " backend");
    }
    // FAT64 in the other byte order.
    byte[] fat = buildFatMachO(true, new int[] {0x0100000c}, new int[] {0}, new byte[][] {buildThinMachO64(0x0100000c, 0, 2, false, false)});
    ByteBuffer be = ByteBuffer.wrap(fat.clone());
    ByteBuffer le = ByteBuffer.wrap(fat).order(ByteOrder.LITTLE_ENDIAN);
    for (int i : new int[] {0, 4, 8, 12, 32}) le.putInt(i, be.getInt(i));
    for (int i : new int[] {16, 24}) le.putLong(i, be.getLong(i));
    check(IosArchive.parseMachO(fat).targets().contains("device"), "byte-swapped FAT64 is read");
    passed++;
  }

  /** A universal build of a big app: its arm64 slice, the one that would run, starts tens of megabytes into the file. */
  private static void testLargeUniversal(Path tmp) throws Exception {
    int at = 40 << 20;
    byte[] x86 = buildThinMachO64(0x01000007, 3, 2, true, false), arm = buildThinMachO64(0x0100000c, 0, 2, true, true);
    byte[] fat = java.util.Arrays.copyOf(buildFatMachO(false, new int[] {0x01000007, 0x0100000c}, new int[] {3, 0}, new byte[][] {x86, arm}), at + arm.length);
    ByteBuffer.wrap(fat).putInt(8 + 20 + 8, at);  // the second slice's offset
    System.arraycopy(arm, 0, fat, at, arm.length);
    byte[] plist = xmlPlist("com.example.big", "Big", "1.0", "1", "Big", "17.0", "iphoneos", List.of(1));
    Path ipa = tmp.resolve("Big.ipa");
    writeZip(ipa, Map.of("Payload/Big.app/Info.plist", plist, "Payload/Big.app/Big", fat));
    Path dir = Files.createDirectories(tmp.resolve("Big.app"));
    Files.write(dir.resolve("Info.plist"), plist);
    Files.write(dir.resolve("Big"), fat);
    for (Path p : List.of(ipa, dir)) {
      IosArchive.Info info = IosArchive.inspect(p);
      eq(true, info.encrypted(), p.getFileName() + " encrypted");
      eq("unsupported", info.recommendedBackend(), p.getFileName() + " backend");
      eq(List.of("x86_64", "arm64"), info.architectures(), p.getFileName() + " archs");
    }
    passed++;
  }

  /** What the launcher (scripts/ios_archive.py) refuses is refused here too, where the page can still say why. */
  private static void testUnsoundBundles(Path tmp) throws Exception {
    List<String> wrong = new ArrayList<>();
    byte[] macho = buildThinMachO64(0x0100000c, 0, 7, false, false);
    byte[] plist = xmlPlist("com.example.a", "A", "1.0", "1", "A", "17.0", "iphonesimulator", List.of(1));
    Path zip = tmp.resolve("unsound.ipa");
    Map<String, Map<String, byte[]>> bundles = new LinkedHashMap<>();
    bundles.put("no bundle id", Map.of("Payload/A.app/Info.plist", xmlPlist("", "A", "1.0", "1", "A", "17.0", "iphonesimulator", List.of(1)), "Payload/A.app/A", macho));
    bundles.put("no executable named", Map.of("Payload/A.app/Info.plist", xmlPlist("com.example.a", "A", "1.0", "1", "", "17.0", "iphonesimulator", List.of(1)), "Payload/A.app/A", macho));
    bundles.put("no executable there", Map.of("Payload/A.app/Info.plist", plist));
    bundles.put("an .ipa without Payload", Map.of("A.app/Info.plist", plist, "A.app/A", macho));
    for (var e : bundles.entrySet()) {
      writeZip(zip, e.getValue());
      refused(wrong, e.getKey(), () -> IosArchive.inspect(zip));
    }
    Path dir = Files.createDirectories(tmp.resolve("Hollow.app"));
    Files.write(dir.resolve("Info.plist"), plist);
    refused(wrong, "no executable in the directory", () -> IosArchive.inspect(dir));

    // Two entries of one name: which of them is read, and which unpacked, is up to the reader.
    writeZip(zip, Map.of("Payload/A.app/Info.plist", plist, "Payload/A.app/A", macho, "Payload/A.app/B", macho));
    byte[] b = Files.readAllBytes(zip);
    byte[] from = "Payload/A.app/B".getBytes(StandardCharsets.US_ASCII);
    for (int i = 0; i + from.length <= b.length; i++) {
      if (java.util.Arrays.equals(b, i, i + from.length, from, 0, from.length)) b[i + from.length - 1] = 'A';
    }
    Files.write(zip, b);
    refused(wrong, "two entries of one name", () -> IosArchive.inspect(zip));

    byte[] encrypted = buildThinMachO64(0x0100000c, 0, 2, true, true);
    refused(wrong, "load commands cut off", () -> IosArchive.parseMachO(java.util.Arrays.copyOf(encrypted, encrypted.length - 8)));
    byte[] count = encrypted.clone();
    ByteBuffer.wrap(count).order(ByteOrder.LITTLE_ENDIAN).putInt(16, 5000);
    refused(wrong, "5000 load commands", () -> IosArchive.parseMachO(count));

    // Of several apps, the one the runner takes: Payload's, whatever comes first in the archive.
    Path two = tmp.resolve("two.app.zip");
    Map<String, byte[]> entries = new LinkedHashMap<>();
    entries.put("Decoy/D.app/Info.plist", xmlPlist("com.example.decoy", "D", "1.0", "1", "D", "17.0", "iphonesimulator", List.of(1)));
    entries.put("Decoy/D.app/D", macho);
    entries.put("Payload/A.app/Info.plist", plist);
    entries.put("Payload/A.app/A", macho);
    writeZip(two, entries);
    String id = IosArchive.inspect(two).bundleId();
    if (!id.equals("com.example.a")) wrong.add("another app than the one that runs: " + id);
    check(wrong.isEmpty(), "unsound bundles:\n  " + String.join("\n  ", wrong));
    passed++;
  }

  private static void refused(List<String> wrong, String what, ThrowingRunnable r) throws InterruptedException {
    String got = outcome(r);
    if (!got.startsWith("java.io.IOException")) wrong.add(what + ": " + got);
  }

  private static void settles(List<String> wrong, String what, ThrowingRunnable r) throws InterruptedException {
    String got = outcome(r);
    if (!got.equals("read") && !got.startsWith("java.io.IOException")) wrong.add(what + ": " + got);
  }

  private static String outcome(ThrowingRunnable r) throws InterruptedException {
    String[] got = {"still going after 5 s"};
    Thread t = new Thread(() -> {
      try {
        r.run();
        got[0] = "read";
      } catch (Throwable e) {
        String s = e.toString();
        got[0] = s.substring(0, Math.min(200, s.length()));
      }
    });
    t.setDaemon(true);
    t.start();
    t.join(5000);
    return got[0];
  }

  // A binary plist by hand: one-byte references and four-byte offsets, the first object on top.

  private static byte[] dictOfOne() {
    return new byte[] {(byte) 0xd1, 1, 2};
  }

  private static byte[] key() {
    return new byte[] {0x51, 'k'};
  }

  private static byte[] array(int... refs) {
    byte[] b = new byte[1 + refs.length];
    b[0] = (byte) (0xa0 | refs.length);
    for (int i = 0; i < refs.length; i++) b[i + 1] = (byte) refs[i];
    return b;
  }

  private static byte[] rawBplist(List<byte[]> objects) {
    ByteArrayOutputStream out = new ByteArrayOutputStream();
    out.writeBytes("bplist00".getBytes(StandardCharsets.US_ASCII));
    List<Integer> offsets = new ArrayList<>();
    for (byte[] o : objects) {
      offsets.add(out.size());
      out.writeBytes(o);
    }
    return withTable(out, offsets, 1);
  }

  private static byte[] withTable(ByteArrayOutputStream out, List<Integer> offsets, int refSize) {
    int table = out.size();
    ByteBuffer end = ByteBuffer.allocate(offsets.size() * 4 + 32);
    for (int o : offsets) end.putInt(o);
    end.position(end.position() + 6);
    end.put((byte) 4).put((byte) refSize).putLong(offsets.size()).putLong(0).putLong(table);
    out.writeBytes(end.array());
    return out.toByteArray();
  }

  /** 50,000 strings of a megabyte in a file of under two: every one of them the same bytes. */
  private static byte[] overlappingStrings() {
    int n = 50_000, length = 1 << 20;
    ByteArrayOutputStream out = new ByteArrayOutputStream();
    out.writeBytes("bplist00".getBytes(StandardCharsets.US_ASCII));
    List<Integer> offsets = new ArrayList<>(List.of(8));
    ByteBuffer array = ByteBuffer.allocate(6 + n * 4);
    array.put((byte) 0xaf).put((byte) 0x12).putInt(n);
    for (int i = 1; i <= n; i++) array.putInt(i);
    out.writeBytes(array.array());
    for (int i = 0; i < n; i++) offsets.add(out.size());
    out.writeBytes(ByteBuffer.allocate(6).put((byte) 0x5f).put((byte) 0x12).putInt(length).array());
    out.writeBytes(new byte[length]);
    return withTable(out, offsets, 4);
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
