package dev.apksim.ios;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.EOFException;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.io.SequenceInputStream;
import java.io.StringReader;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.LinkOption;
import java.nio.file.Path;
import java.nio.file.StandardOpenOption;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.Enumeration;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.zip.ZipEntry;
import java.util.zip.ZipFile;
import javax.xml.XMLConstants;
import javax.xml.parsers.DocumentBuilder;
import javax.xml.parsers.DocumentBuilderFactory;
import javax.xml.parsers.ParserConfigurationException;
import org.w3c.dom.Document;
import org.w3c.dom.Element;
import org.w3c.dom.Node;
import org.w3c.dom.NodeList;
import org.xml.sax.InputSource;
import org.xml.sax.SAXException;

/**
 * Pure-Java inspector for iOS app bundles: {@code .ipa}, {@code .app.zip}, and {@code .app} directories.
 *
 * <p>Reads {@code Info.plist} (XML and Apple binary {@code bplist00}) and inspects the main Mach-O executable
 * (thin 32/64-bit, universal FAT, and FAT64) for architectures, target platform ({@code simulator} vs {@code device}),
 * and FairPlay encryption ({@code LC_ENCRYPTION_INFO} / {@code LC_ENCRYPTION_INFO_64}). Rejects archives with path
 * traversal ({@code ..}, leading {@code /}, backslashes, or NUL bytes) before reading entries.
 */
public final class IosArchive {
  private IosArchive() {}

  /** Maximum Info.plist bytes read into memory. */
  static final int MAX_PLIST_BYTES = 4 << 20;
  /** Maximum load-command bytes read of a Mach-O slice. */
  static final int MAX_MACHO_COMMANDS = 16 << 20;
  /** Maximum size of an executable: a slice may start anywhere in it, and a ZIP entry is inflated up to there. */
  static final long MAX_EXECUTABLE_BYTES = 1L << 30;
  /** Maximum ZIP entries scanned during inspection. */
  static final int MAX_ZIP_ENTRIES = 100_000;
  /** Maximum extracted size for {@link #extractSafe}. */
  static final long MAX_EXTRACT_BYTES = 4L << 30;

  // Mach-O magics
  private static final int MH_MAGIC = 0xfeedface;
  private static final int MH_CIGAM = 0xcefaedfe;
  private static final int MH_MAGIC_64 = 0xfeedfacf;
  private static final int MH_CIGAM_64 = 0xcffaedfe;
  private static final int FAT_MAGIC = 0xcafebabe;
  private static final int FAT_CIGAM = 0xbebafeca;
  private static final int FAT_MAGIC_64 = 0xcafebabf;
  private static final int FAT_CIGAM_64 = 0xbfbafeca;

  // CPU types
  private static final int CPU_TYPE_X86 = 7;
  private static final int CPU_TYPE_X86_64 = 0x01000007;
  private static final int CPU_TYPE_ARM = 12;
  private static final int CPU_TYPE_ARM64 = 0x0100000c;
  private static final int CPU_SUBTYPE_ARM64E = 2;

  // Load commands
  private static final int LC_ENCRYPTION_INFO = 0x21;
  private static final int LC_VERSION_MIN_IPHONEOS = 0x25;
  private static final int LC_ENCRYPTION_INFO_64 = 0x2c;
  private static final int LC_BUILD_VERSION = 0x32;

  // LC_BUILD_VERSION platforms
  private static final int PLATFORM_MACOS = 1;
  private static final int PLATFORM_IOS = 2;
  private static final int PLATFORM_TVOS = 3;
  private static final int PLATFORM_WATCHOS = 4;
  private static final int PLATFORM_MACCATALYST = 6;
  private static final int PLATFORM_IOSSIMULATOR = 7;
  private static final int PLATFORM_TVOSSIMULATOR = 8;
  private static final int PLATFORM_WATCHOSSIMULATOR = 9;
  private static final int PLATFORM_VISIONOS = 11;
  private static final int PLATFORM_VISIONOSSIMULATOR = 12;

  /** Parsed metadata from an iOS bundle. */
  public record Info(
      String bundleId,
      String displayName,
      String shortVersion,
      String bundleVersion,
      String executable,
      String minimumOsVersion,
      String dtPlatformName,
      List<Integer> deviceFamilies,
      List<String> architectures,
      String iosTarget,
      boolean encrypted,
      String recommendedBackend,
      String supportReason) {}

  /** Mach-O summary across all slices in the executable. */
  record MachOInfo(List<String> architectures, Set<String> targets, boolean encrypted) {}

  /** Whether a filename has an iOS bundle extension ({@code .ipa}, {@code .app.zip}, or {@code .app}). */
  public static boolean isIosName(String name) {
    if (name == null) return false;
    String n = name.toLowerCase(Locale.ROOT);
    return n.endsWith(".ipa") || n.endsWith(".app.zip") || n.endsWith(".app");
  }

  /**
   * Whether the name somebody gave a build is an iOS archive's ({@code .ipa} or {@code .app.zip}). Not {@code .app}: a
   * directory's, which is never sent or downloaded, and how many an Android package name ends.
   */
  public static boolean isIosArchiveName(String name) {
    return isIosName(name) && !name.toLowerCase(Locale.ROOT).endsWith(".app");
  }

  /** Whether {@code path} names an iOS bundle by extension or directory layout. */
  public static boolean isIosPath(Path path) {
    if (path == null) return false;
    String n = path.getFileName() == null ? "" : path.getFileName().toString();
    if (isIosName(n)) return true;
    if (Files.isDirectory(path) && Files.isRegularFile(path.resolve("Info.plist"))) return true;
    return false;
  }

  /**
   * Inspects whether a regular ZIP file holds an iOS bundle ({@code Payload/<Name>.app/Info.plist} or
   * {@code <Name>.app/Info.plist}) rather than an Android APK ({@code AndroidManifest.xml}).
   */
  public static boolean isIosZip(Path file) {
    if (file == null || !Files.isRegularFile(file)) return false;
    try (ZipFile zf = new ZipFile(file.toFile(), StandardCharsets.UTF_8)) {
      if (zf.getEntry("AndroidManifest.xml") != null) return false;
      Enumeration<? extends ZipEntry> en = zf.entries();
      int count = 0;
      while (en.hasMoreElements()) {
        if (++count > MAX_ZIP_ENTRIES) return false;
        String name = en.nextElement().getName();
        if (findBundleRootFromPlist(name) != null) return true;
      }
    } catch (IOException | RuntimeException e) {
      return false;
    }
    return false;
  }

  /** The extension the launcher needs on an archive of this content: {@code .ipa} is for one with a {@code Payload/}. */
  public static String zipExtension(Path file) throws IOException {
    try (ZipFile zf = new ZipFile(file.toFile(), StandardCharsets.UTF_8)) {
      for (Enumeration<? extends ZipEntry> en = zf.entries(); en.hasMoreElements(); ) {
        String root = findBundleRootFromPlist(en.nextElement().getName());
        if (root != null && root.startsWith("Payload/")) return ".ipa";
      }
    }
    return ".app.zip";
  }

  /** Inspects a {@code .ipa}, {@code .app.zip}, or {@code .app} directory. */
  public static Info inspect(Path path) throws IOException {
    if (path == null || !Files.exists(path)) {
      throw new IOException("iOS bundle does not exist: " + path);
    }
    if (Files.isDirectory(path)) {
      return inspectAppDir(path);
    }
    return inspectZip(path);
  }

  private static Info inspectAppDir(Path dir) throws IOException {
    Path realRoot = dir.toRealPath();
    Path plistPath = realRoot.resolve("Info.plist");
    if (!Files.isRegularFile(plistPath, LinkOption.NOFOLLOW_LINKS)) {
      throw new IOException("not an iOS .app directory (missing Info.plist): " + dir);
    }
    byte[] plistBytes = readBounded(plistPath, MAX_PLIST_BYTES);
    Map<String, Object> plist = parsePlist(plistBytes);
    String exec = executableOf(plist);
    Path execPath = realRoot.resolve(exec);
    if (!Files.isRegularFile(execPath)) throw new IOException("the app's executable is missing: " + exec);
    Path realExec = execPath.toRealPath();
    if (!realExec.startsWith(realRoot)) {
      throw new IOException("CFBundleExecutable symlink escapes bundle directory: " + exec);
    }
    MachOInfo macho;
    try (InputStream in = Files.newInputStream(realExec)) {
      macho = parseMachO(in, Files.size(realExec));
    }
    String fallbackName = dir.getFileName() == null ? "App" : stripAppSuffix(dir.getFileName().toString());
    return buildInfo(plist, macho, fallbackName);
  }

  private static Info inspectZip(Path zipPath) throws IOException {
    try (ZipFile zf = new ZipFile(zipPath.toFile(), StandardCharsets.UTF_8)) {
      boolean ipa = zipPath.toString().toLowerCase(Locale.ROOT).endsWith(".ipa");
      Set<String> names = new HashSet<>();
      String bundlePrefix = null;
      ZipEntry plistEntry = null;
      Enumeration<? extends ZipEntry> en = zf.entries();
      int count = 0;
      while (en.hasMoreElements()) {
        if (++count > MAX_ZIP_ENTRIES) {
          throw new IOException("iOS archive has more than " + MAX_ZIP_ENTRIES + " entries");
        }
        ZipEntry e = en.nextElement();
        String name = e.getName();
        validateZipEntryName(name);
        // Which of the two is read, and which is unpacked, is up to the reader.
        if (!names.add(name)) throw new IOException("two zip entries are named " + name);
        String root = findBundleRootFromPlist(name);
        if (root == null || ipa && !root.startsWith("Payload/")) continue;
        if (bundlePrefix == null || BUNDLE_ORDER.compare(root, bundlePrefix) < 0) {
          bundlePrefix = root;
          plistEntry = e;
        }
      }
      if (plistEntry == null) {
        throw new IOException(ipa ? "not an .ipa (missing Payload/*.app/Info.plist)"
            : "not an iOS archive (missing Payload/*.app/Info.plist or *.app/Info.plist)");
      }
      byte[] plistBytes = readZipEntryBounded(zf, plistEntry, MAX_PLIST_BYTES);
      Map<String, Object> plist = parsePlist(plistBytes);
      String exec = executableOf(plist);
      ZipEntry execEntry = zf.getEntry(bundlePrefix + exec);
      if (execEntry == null || execEntry.isDirectory()) throw new IOException("the app's executable is missing: " + exec);
      MachOInfo macho;
      try (InputStream in = zf.getInputStream(execEntry)) {
        macho = parseMachO(in, execEntry.getSize());
      }
      String dirName = bundlePrefix;
      if (dirName.endsWith("/")) dirName = dirName.substring(0, dirName.length() - 1);
      int slash = dirName.lastIndexOf('/');
      if (slash >= 0) dirName = dirName.substring(slash + 1);
      return buildInfo(plist, macho, stripAppSuffix(dirName));
    }
  }

  /**
   * Safely extracts a ZIP archive into {@code targetDir}, rejecting any path traversal, absolute path, backslash,
   * NUL byte, symlink escape, or excessive size/count.
   */
  public static void extractSafe(Path zipPath, Path targetDir) throws IOException {
    Files.createDirectories(targetDir);
    Path realRoot = targetDir.toRealPath();
    long totalBytes = 0;
    int count = 0;
    try (ZipFile zf = new ZipFile(zipPath.toFile(), StandardCharsets.UTF_8)) {
      Enumeration<? extends ZipEntry> en = zf.entries();
      while (en.hasMoreElements()) {
        if (++count > MAX_ZIP_ENTRIES) {
          throw new IOException("archive exceeds " + MAX_ZIP_ENTRIES + " entries");
        }
        ZipEntry e = en.nextElement();
        String name = e.getName();
        validateZipEntryName(name);
        Path dest = realRoot.resolve(name).normalize();
        if (!dest.startsWith(realRoot) || dest.equals(realRoot)) {
          throw new IOException("zip entry escapes target directory: " + name);
        }
        if (e.isDirectory()) {
          Files.createDirectories(dest);
          if (!dest.toRealPath().startsWith(realRoot)) {
            throw new IOException("zip directory escapes target directory: " + name);
          }
          continue;
        }
        Files.createDirectories(dest.getParent());
        if (!dest.getParent().toRealPath().startsWith(realRoot)) {
          throw new IOException("zip parent escapes target directory: " + name);
        }
        try (InputStream in = zf.getInputStream(e);
            OutputStream out = Files.newOutputStream(dest, StandardOpenOption.CREATE_NEW, StandardOpenOption.WRITE)) {
          byte[] buf = new byte[1 << 16];
          for (int n; (n = in.read(buf)) > 0; ) {
            totalBytes += n;
            if (totalBytes > MAX_EXTRACT_BYTES) {
              throw new IOException("archive exceeds extraction limit (" + (MAX_EXTRACT_BYTES >> 20) + " MB)");
            }
            out.write(buf, 0, n);
          }
        }
      }
    }
  }

  /** Rejects unsafe ZIP entry names (zip-slip, absolute paths, backslashes, NUL bytes). */
  public static void validateZipEntryName(String name) throws IOException {
    if (name == null || name.isEmpty()) throw new IOException("empty zip entry name");
    if (name.startsWith("/") || name.contains("\\") || name.indexOf('\0') >= 0) {
      throw new IOException("unsafe zip entry path: " + name);
    }
    String trimmed = name.endsWith("/") ? name.substring(0, name.length() - 1) : name;
    for (String seg : trimmed.split("/", -1)) {
      if (seg.equals("..") || seg.equals(".")) {
        throw new IOException("zip path traversal rejected: " + name);
      }
    }
  }

  /** The main executable's name: a file directly in the bundle, as Apple's tools make it and the launcher wants it. */
  private static String executableOf(Map<String, Object> plist) throws IOException {
    String exec = stringOf(plist.get("CFBundleExecutable"));
    if (exec == null || exec.isBlank() || exec.contains("/") || exec.contains("\\") || exec.indexOf('\0') >= 0
        || exec.equals(".") || exec.equals("..")) {
      throw new IOException("Info.plist names no usable CFBundleExecutable" + (exec == null ? "" : ": " + exec));
    }
    return exec;
  }

  /** Of an archive's apps, the one the runner takes: Payload's, else one at the top, else one a directory down. */
  private static final Comparator<String> BUNDLE_ORDER = Comparator
      .comparing((String root) -> root.startsWith("Payload/") ? 0 : root.indexOf('/') == root.length() - 1 ? 1 : 2)
      .thenComparing(Comparator.naturalOrder());

  /**
   * Matches {@code <App>.app/Info.plist} at top-level or one directory deep (including {@code Payload/<App>.app/Info.plist}),
   * ignoring {@code __MACOSX/}, and returns the bundle prefix ending with {@code /}, or null.
   */
  static String findBundleRootFromPlist(String entryName) {
    if (entryName == null || !entryName.endsWith("/Info.plist") || entryName.startsWith("__MACOSX/")) return null;
    String[] parts = entryName.split("/");
    if (parts.length == 3 && !parts[0].isEmpty() && parts[1].endsWith(".app") && parts[2].equals("Info.plist")) {
      return parts[0] + "/" + parts[1] + "/";
    }
    if (parts.length == 2 && parts[0].endsWith(".app") && parts[1].equals("Info.plist")) {
      return parts[0] + "/";
    }
    return null;
  }

  private static String stripAppSuffix(String name) {
    return name.endsWith(".app") ? name.substring(0, name.length() - 4) : name;
  }

  private static Info buildInfo(Map<String, Object> plist, MachOInfo macho, String fallbackName) throws IOException {
    String bundleId = stringOf(plist.get("CFBundleIdentifier"));
    if (bundleId == null || bundleId.isBlank()) throw new IOException("Info.plist has no CFBundleIdentifier");
    String displayName = stringOf(plist.get("CFBundleDisplayName"));
    if (displayName == null || displayName.isEmpty()) displayName = stringOf(plist.get("CFBundleName"));
    if (displayName == null || displayName.isEmpty()) displayName = fallbackName;
    String shortVersion = nonNull(stringOf(plist.get("CFBundleShortVersionString")));
    String bundleVersion = nonNull(stringOf(plist.get("CFBundleVersion")));
    String executable = nonNull(stringOf(plist.get("CFBundleExecutable")));
    String minOs = nonNull(stringOf(plist.get("MinimumOSVersion")));
    String dtPlatform = nonNull(stringOf(plist.get("DTPlatformName")));
    List<Integer> families = parseDeviceFamilies(plist.get("UIDeviceFamily"));

    String iosTarget = resolveTarget(macho, dtPlatform);
    String backend;
    String reason;
    if (macho.encrypted()) {
      backend = "unsupported";
      reason = "FairPlay-encrypted App Store binary (cryptid != 0): rebuild an unencrypted .ipa or simulator .app";
    } else if ("simulator".equals(iosTarget)) {
      backend = "coresim";
      reason = "iOS Simulator build (runs headless via CoreSimulator diet mode on macOS)";
    } else if ("device".equals(iosTarget)) {
      if (macho.architectures().contains("arm64") || macho.architectures().contains("arm64e")) {
        backend = "uikitmac";
        reason = "Unencrypted arm64 iOS device build (runs on Apple Silicon via UIKitForMac)";
      } else {
        backend = "unsupported";
        reason = "iOS device build lacks an arm64 slice (" + String.join(", ", macho.architectures()) + ")";
      }
    } else {
      backend = "unsupported";
      reason = macho.targets().isEmpty() ? "could not determine iOS target platform from Mach-O or Info.plist"
          : "built for " + String.join(", ", macho.targets()) + ", not for iPhone or iPad";
    }
    return new Info(bundleId, displayName, shortVersion, bundleVersion, executable, minOs, dtPlatform,
        List.copyOf(families), List.copyOf(macho.architectures()), iosTarget, macho.encrypted(), backend, reason);
  }

  private static String resolveTarget(MachOInfo macho, String dtPlatform) {
    if (macho.targets().contains("simulator")) return "simulator";
    if (macho.targets().contains("device")) return "device";
    if (!macho.targets().isEmpty()) return "unknown";  // it says which platform it is for: not iOS
    String dt = dtPlatform.toLowerCase(Locale.ROOT);
    if (dt.equals("iphonesimulator")) return "simulator";
    if (dt.equals("iphoneos")) return "device";
    if (macho.architectures().contains("x86_64") || macho.architectures().contains("i386")) return "simulator";
    return "unknown";
  }

  private static List<Integer> parseDeviceFamilies(Object raw) {
    List<Integer> out = new ArrayList<>();
    if (raw instanceof List<?> list) {
      for (Object item : list) {
        if (item instanceof Number n) out.add(n.intValue());
        else if (item instanceof String s) {
          try {
            out.add(Integer.parseInt(s.strip()));
          } catch (NumberFormatException ignored) {
            // ignore non-numeric entry
          }
        }
      }
    } else if (raw instanceof Number n) {
      out.add(n.intValue());
    }
    return out;
  }

  private static String stringOf(Object o) {
    return o instanceof String s ? s : null;
  }

  private static String nonNull(String s) {
    return s == null ? "" : s;
  }

  private static byte[] readBounded(Path file, int maxBytes) throws IOException {
    try (InputStream in = Files.newInputStream(file)) {
      return readStreamBounded(in, maxBytes);
    }
  }

  private static byte[] readZipEntryBounded(ZipFile zf, ZipEntry e, int maxBytes) throws IOException {
    try (InputStream in = zf.getInputStream(e)) {
      return readStreamBounded(in, maxBytes);
    }
  }

  private static byte[] readStreamBounded(InputStream in, int maxBytes) throws IOException {
    ByteArrayOutputStream out = new ByteArrayOutputStream(Math.min(maxBytes, 65536));
    byte[] buf = new byte[16384];
    int remaining = maxBytes;
    while (remaining > 0) {
      int n = in.read(buf, 0, Math.min(buf.length, remaining));
      if (n < 0) break;
      out.write(buf, 0, n);
      remaining -= n;
    }
    return out.toByteArray();
  }

  // ------------------------------------------------------------------ Mach-O parser

  static MachOInfo parseMachO(byte[] data) throws IOException {
    return parseMachO(new ByteArrayInputStream(data), data.length);
  }

  /** Reads `in`, an executable of `length` bytes, forwards and only as far as its last slice's load commands. */
  private static MachOInfo parseMachO(InputStream in, long length) throws IOException {
    if (length > MAX_EXECUTABLE_BYTES) throw new IOException("the executable is larger than " + (MAX_EXECUTABLE_BYTES >> 20) + " MB");
    byte[] head = readFully(in, 8, "Mach-O executable");
    Set<String> archs = new LinkedHashSet<>();
    Set<String> targets = new LinkedHashSet<>();
    boolean[] encrypted = {false};
    int magicBe = readIntBe(head, 0);
    if (magicBe == FAT_MAGIC || magicBe == FAT_CIGAM) {
      parseFat(in, head, length, false, magicBe == FAT_MAGIC, archs, targets, encrypted);
    } else if (magicBe == FAT_MAGIC_64 || magicBe == FAT_CIGAM_64) {
      parseFat(in, head, length, true, magicBe == FAT_MAGIC_64, archs, targets, encrypted);
    } else {
      parseThinSlice(new SequenceInputStream(new ByteArrayInputStream(head), in), length, archs, targets, encrypted);
    }
    return new MachOInfo(new ArrayList<>(archs), targets, encrypted[0]);
  }

  private static byte[] readFully(InputStream in, int n, String what) throws IOException {
    byte[] b = in.readNBytes(n);
    if (b.length < n) throw new IOException(what + " is truncated");
    return b;
  }

  private static void parseFat(InputStream in, byte[] head, long length, boolean fat64, boolean bigEndian,
      Set<String> archs, Set<String> targets, boolean[] encrypted) throws IOException {
    int nfat = bigEndian ? readIntBe(head, 4) : readIntLe(head, 4);
    if (nfat <= 0 || nfat > 64) throw new IOException("invalid FAT slice count: " + nfat);
    int entrySize = fat64 ? 32 : 20;
    byte[] table = readFully(in, nfat * entrySize, "FAT Mach-O slice table");
    List<long[]> slices = new ArrayList<>();  // offset, size
    for (int i = 0; i < nfat; i++) {
      int pos = i * entrySize;
      int cputype = bigEndian ? readIntBe(table, pos) : readIntLe(table, pos);
      int cpusubtype = bigEndian ? readIntBe(table, pos + 4) : readIntLe(table, pos + 4);
      long offset = fat64
          ? (bigEndian ? readLongBe(table, pos + 8) : readLongLe(table, pos + 8))
          : Integer.toUnsignedLong(bigEndian ? readIntBe(table, pos + 8) : readIntLe(table, pos + 8));
      long size = fat64
          ? (bigEndian ? readLongBe(table, pos + 16) : readLongLe(table, pos + 16))
          : Integer.toUnsignedLong(bigEndian ? readIntBe(table, pos + 12) : readIntLe(table, pos + 12));
      if (offset < 0 || size < 0 || offset > length || size > length - offset) {
        throw new IOException("FAT Mach-O slice " + i + " extends past the end of the file");
      }
      archs.add(archName(cputype, cpusubtype));
      slices.add(new long[] {offset, size});
    }
    slices.sort(Comparator.comparingLong(slice -> slice[0]));
    long at = head.length + table.length, free = at;
    for (long[] slice : slices) {
      if (slice[0] < free) throw new IOException("FAT Mach-O slices overlap");
      try {
        in.skipNBytes(slice[0] - at);
      } catch (EOFException e) {
        throw new IOException("Mach-O executable is truncated");
      }
      at = slice[0] + parseThinSlice(in, slice[1], archs, targets, encrypted);
      free = slice[0] + slice[1];
    }
  }

  /** Reads a slice's header and load commands from `in`, at its start; returns how many bytes they were. */
  private static int parseThinSlice(InputStream in, long size, Set<String> archs, Set<String> targets, boolean[] encrypted)
      throws IOException {
    byte[] header = readFully(in, 28, "Mach-O slice");
    int magicBe = readIntBe(header, 0);
    boolean is64;
    boolean littleEndian;
    if (magicBe == MH_CIGAM_64) {
      is64 = true;
      littleEndian = true;
    } else if (magicBe == MH_MAGIC_64) {
      is64 = true;
      littleEndian = false;
    } else if (magicBe == MH_CIGAM) {
      is64 = false;
      littleEndian = true;
    } else if (magicBe == MH_MAGIC) {
      is64 = false;
      littleEndian = false;
    } else {
      throw new IOException(String.format("unknown Mach-O magic: 0x%08x", magicBe));
    }
    if (is64) readFully(in, 4, "Mach-O header");
    int headerSize = is64 ? 32 : 28;
    ByteOrder order = littleEndian ? ByteOrder.LITTLE_ENDIAN : ByteOrder.BIG_ENDIAN;
    ByteBuffer bb = ByteBuffer.wrap(header).order(order);
    String arch = archName(bb.getInt(4), bb.getInt(8));
    int ncmds = bb.getInt(16);
    int sizeofcmds = bb.getInt(20);
    archs.add(arch);
    if (ncmds < 0 || ncmds > 4096) throw new IOException("invalid Mach-O load command count: " + ncmds);
    if (sizeofcmds < 0 || sizeofcmds > MAX_MACHO_COMMANDS || sizeofcmds > size - headerSize) {
      throw new IOException("Mach-O load commands extend past the end of the slice");
    }
    bb = ByteBuffer.wrap(readFully(in, sizeofcmds, "Mach-O executable")).order(order);
    int cmdPos = 0;
    for (int i = 0; i < ncmds; i++) {
      // Not passed over: what is not read may be the command that says the slice is encrypted.
      if (sizeofcmds - cmdPos < 8) throw new IOException("Mach-O load commands are truncated");
      int cmd = bb.getInt(cmdPos);
      int cmdsize = bb.getInt(cmdPos + 4);
      if (cmdsize < 8 || cmdsize > sizeofcmds - cmdPos) throw new IOException("invalid Mach-O load command size: " + cmdsize);
      if (cmd == LC_BUILD_VERSION) {
        if (cmdsize < 24) throw new IOException("LC_BUILD_VERSION is truncated");
        targets.add(mapBuildPlatform(bb.getInt(cmdPos + 8)));
      } else if (cmd == LC_VERSION_MIN_IPHONEOS) {
        if ("x86_64".equals(arch) || "i386".equals(arch)) targets.add("simulator");
        else targets.add("device");
      } else if (cmd == LC_ENCRYPTION_INFO || cmd == LC_ENCRYPTION_INFO_64) {
        if (cmdsize < 20) throw new IOException("LC_ENCRYPTION_INFO is truncated");
        if (bb.getInt(cmdPos + 16) != 0) encrypted[0] = true;
      }
      cmdPos += cmdsize;
    }
    return headerSize + sizeofcmds;
  }

  private static String mapBuildPlatform(int platform) {
    return switch (platform) {
      case PLATFORM_IOSSIMULATOR -> "simulator";
      case PLATFORM_IOS -> "device";
      case PLATFORM_TVOS, PLATFORM_TVOSSIMULATOR -> "tvos";
      case PLATFORM_WATCHOS, PLATFORM_WATCHOSSIMULATOR -> "watchos";
      case PLATFORM_VISIONOS, PLATFORM_VISIONOSSIMULATOR -> "visionos";
      case PLATFORM_MACCATALYST -> "maccatalyst";
      case PLATFORM_MACOS -> "macos";
      default -> "platform " + platform;
    };
  }

  private static String archName(int cputype, int cpusubtype) {
    return switch (cputype) {
      case CPU_TYPE_ARM64 -> (cpusubtype & 0xff) == CPU_SUBTYPE_ARM64E ? "arm64e" : "arm64";
      case CPU_TYPE_X86_64 -> "x86_64";
      case CPU_TYPE_ARM -> "armv7";
      case CPU_TYPE_X86 -> "i386";
      default -> String.format("cpu-0x%x", cputype);
    };
  }

  // ------------------------------------------------------------------ Plist parser (XML & bplist00)

  @SuppressWarnings("unchecked")
  static Map<String, Object> parsePlist(byte[] bytes) throws IOException {
    if (bytes == null || bytes.length < 8) {
      throw new IOException("Info.plist is empty or truncated");
    }
    if (isBinaryPlist(bytes)) {
      Object top = new BinaryPlistParser(bytes).parse();
      if (top instanceof Map<?, ?> map) return (Map<String, Object>) map;
      throw new IOException("binary Info.plist root is not a dictionary");
    }
    return parseXmlPlist(bytes);
  }

  private static boolean isBinaryPlist(byte[] b) {
    return b.length >= 8 && b[0] == 'b' && b[1] == 'p' && b[2] == 'l' && b[3] == 'i'
        && b[4] == 's' && b[5] == 't' && b[6] == '0' && b[7] == '0';
  }

  private static Map<String, Object> parseXmlPlist(byte[] bytes) throws IOException {
    try {
      DocumentBuilderFactory dbf = DocumentBuilderFactory.newInstance();
      dbf.setFeature(XMLConstants.FEATURE_SECURE_PROCESSING, true);
      dbf.setFeature("http://xml.org/sax/features/external-general-entities", false);
      dbf.setFeature("http://xml.org/sax/features/external-parameter-entities", false);
      dbf.setFeature("http://apache.org/xml/features/nonvalidating/load-external-dtd", false);
      dbf.setXIncludeAware(false);
      dbf.setExpandEntityReferences(false);
      DocumentBuilder db = dbf.newDocumentBuilder();
      // Apple XML plists declare <!DOCTYPE plist ...>; answer with an empty DTD so nothing touches disk or network.
      db.setEntityResolver((publicId, systemId) -> new InputSource(new StringReader("")));
      db.setErrorHandler(new org.xml.sax.helpers.DefaultHandler());  // the default prints to stderr besides throwing
      Document doc = db.parse(new ByteArrayInputStream(bytes));
      Element root = doc.getDocumentElement();
      if (root == null || !"plist".equals(root.getTagName())) {
        throw new IOException("XML Info.plist has no <plist> root");
      }
      Element first = firstChildElement(root);
      if (first == null || !"dict".equals(first.getTagName())) {
        throw new IOException("XML Info.plist root element is not <dict>");
      }
      return parseXmlDict(first, 0);
    } catch (ParserConfigurationException | SAXException e) {
      throw new IOException("invalid XML Info.plist: " + e.getMessage(), e);
    }
  }

  private static Map<String, Object> parseXmlDict(Element dict, int depth) throws IOException {
    if (depth > 32) throw new IOException("XML plist nesting too deep");
    Map<String, Object> out = new LinkedHashMap<>();
    NodeList children = dict.getChildNodes();
    String currentKey = null;
    for (int i = 0; i < children.getLength(); i++) {
      Node n = children.item(i);
      if (!(n instanceof Element el)) continue;
      if ("key".equals(el.getTagName())) {
        currentKey = el.getTextContent();
      } else if (currentKey != null) {
        out.put(currentKey, parseXmlValue(el, depth + 1));
        currentKey = null;
      }
    }
    return out;
  }

  private static Object parseXmlValue(Element el, int depth) throws IOException {
    if (depth > 32) throw new IOException("XML plist nesting too deep");
    return switch (el.getTagName()) {
      case "string", "date" -> el.getTextContent();
      case "integer" -> {
        try {
          yield Long.parseLong(el.getTextContent().strip());
        } catch (NumberFormatException e) {
          yield el.getTextContent().strip();
        }
      }
      case "real" -> {
        try {
          yield Double.parseDouble(el.getTextContent().strip());
        } catch (NumberFormatException e) {
          yield el.getTextContent().strip();
        }
      }
      case "true" -> Boolean.TRUE;
      case "false" -> Boolean.FALSE;
      case "data" -> el.getTextContent().replaceAll("\\s+", "");
      case "dict" -> parseXmlDict(el, depth + 1);
      case "array" -> {
        List<Object> arr = new ArrayList<>();
        NodeList children = el.getChildNodes();
        for (int i = 0; i < children.getLength(); i++) {
          if (children.item(i) instanceof Element child) {
            arr.add(parseXmlValue(child, depth + 1));
          }
        }
        yield arr;
      }
      default -> el.getTextContent();
    };
  }

  private static Element firstChildElement(Element parent) {
    NodeList children = parent.getChildNodes();
    for (int i = 0; i < children.getLength(); i++) {
      if (children.item(i) instanceof Element el) return el;
    }
    return null;
  }

  /** Pure-Java parser for Apple binary property lists ({@code bplist00}). */
  private static final class BinaryPlistParser {
    private static final int MAX_OBJECTS = 200_000;
    private static final int MAX_DEPTH = 32;

    private final byte[] data;
    /** Each object as read, by its index: a value several others share is read once. */
    private Object[] objects;
    private boolean[] reading;
    /** What objects may still take of the file: laid over one another, a small file's would add up to any size. */
    private long budget;
    private int offsetIntSize;
    private int objectRefSize;
    private long numObjects;
    private long topObject;
    private long offsetTableOffset;

    BinaryPlistParser(byte[] data) {
      this.data = data;
    }

    Object parse() throws IOException {
      if (data.length < 40) throw new IOException("binary plist is truncated");
      int trailer = data.length - 32;
      offsetIntSize = data[trailer + 6] & 0xff;
      objectRefSize = data[trailer + 7] & 0xff;
      numObjects = readLongBe(data, trailer + 8);
      topObject = readLongBe(data, trailer + 16);
      offsetTableOffset = readLongBe(data, trailer + 24);
      if (!validIntSize(offsetIntSize) || !validIntSize(objectRefSize)) {
        throw new IOException("invalid binary plist int sizes: " + offsetIntSize + "/" + objectRefSize);
      }
      if (numObjects <= 0 || numObjects > MAX_OBJECTS) {
        throw new IOException("invalid binary plist object count: " + numObjects);
      }
      if (topObject < 0 || topObject >= numObjects) {
        throw new IOException("invalid binary plist top object: " + topObject);
      }
      long tableBytes = numObjects * offsetIntSize;
      if (offsetTableOffset < 8 || offsetTableOffset > trailer - tableBytes) {
        throw new IOException("binary plist offset table out of bounds");
      }
      objects = new Object[(int) numObjects];
      reading = new boolean[(int) numObjects];
      budget = offsetTableOffset;
      return readObject((int) topObject, 0);
    }

    private static boolean validIntSize(int sz) {
      return sz == 1 || sz == 2 || sz == 4 || sz == 8;
    }

    private int objectOffset(int index) throws IOException {
      if (index < 0 || index >= numObjects) {
        throw new IOException("binary plist object ref out of range: " + index);
      }
      long pos = offsetTableOffset + (long) index * offsetIntSize;
      long off = readUnsignedIntBe(data, (int) pos, offsetIntSize);
      if (off < 8 || off >= offsetTableOffset) {
        throw new IOException("binary plist object offset out of range: " + off);
      }
      return (int) off;
    }

    private Object readObject(int index, int depth) throws IOException {
      if (depth > MAX_DEPTH) throw new IOException("binary plist nesting too deep");
      int off = objectOffset(index);
      if (objects[index] != null) return objects[index];
      if (reading[index]) throw new IOException("binary plist object " + index + " holds itself");
      reading[index] = true;
      Object o = readObjectAt(off, depth);
      reading[index] = false;
      return objects[index] = o;
    }

    private void take(long bytes) throws IOException {
      budget -= bytes;
      if (budget < 0) throw new IOException("binary plist objects overlap");
    }

    private Object readObjectAt(int off, int depth) throws IOException {
      int marker = data[off] & 0xff;
      int type = (marker >>> 4) & 0x0f;
      int info = marker & 0x0f;
      return switch (type) {
        case 0x0 -> switch (info) {
          case 0x0, 0xf -> null;
          case 0x8 -> Boolean.FALSE;
          case 0x9 -> Boolean.TRUE;
          default -> throw new IOException("unknown binary plist singleton: 0x" + Integer.toHexString(marker));
        };
        case 0x1 -> {
          int byteCount = 1 << info;
          if (byteCount > 16 || off + 1 + byteCount > offsetTableOffset) {
            throw new IOException("binary plist integer out of bounds");
          }
          yield readSignedIntBe(data, off + 1, byteCount);
        }
        case 0x2 -> {
          int byteCount = 1 << info;
          if (off + 1 + byteCount > offsetTableOffset) throw new IOException("binary plist real out of bounds");
          if (byteCount == 4) yield (double) Float.intBitsToFloat(readIntBe(data, off + 1));
          if (byteCount == 8) yield Double.longBitsToDouble(readLongBe(data, off + 1));
          throw new IOException("unsupported binary plist real size: " + byteCount);
        }
        case 0x3 -> {
          if (info != 3 || off + 9 > offsetTableOffset) throw new IOException("binary plist date out of bounds");
          yield Double.longBitsToDouble(readLongBe(data, off + 1));
        }
        case 0x4 -> {
          long[] lenAndPos = readLength(off, info);
          int len = checkCount(lenAndPos[0]);
          int pos = (int) lenAndPos[1];
          if (pos + len > offsetTableOffset) throw new IOException("binary plist data out of bounds");
          take(len);
          byte[] out = new byte[len];
          System.arraycopy(data, pos, out, 0, len);
          yield out;
        }
        case 0x5 -> {
          long[] lenAndPos = readLength(off, info);
          int len = checkCount(lenAndPos[0]);
          int pos = (int) lenAndPos[1];
          if (pos + len > offsetTableOffset) throw new IOException("binary plist ASCII string out of bounds");
          take(len);
          yield new String(data, pos, len, StandardCharsets.ISO_8859_1);
        }
        case 0x6 -> {
          long[] lenAndPos = readLength(off, info);
          int chars = checkCount(lenAndPos[0]);
          int pos = (int) lenAndPos[1];
          long byteLen = (long) chars * 2;
          if (byteLen > MAX_PLIST_BYTES || pos + byteLen > offsetTableOffset) {
            throw new IOException("binary plist UTF-16 string out of bounds");
          }
          take(byteLen);
          yield new String(data, pos, (int) byteLen, StandardCharsets.UTF_16BE);
        }
        case 0x8 -> {
          int byteCount = info + 1;
          if (byteCount > 8 || off + 1 + byteCount > offsetTableOffset) throw new IOException("binary plist UID out of bounds");
          yield readUnsignedIntBe(data, off + 1, byteCount);
        }
        case 0xa, 0xc -> {
          long[] lenAndPos = readLength(off, info);
          int count = checkCount(lenAndPos[0]);
          int pos = (int) lenAndPos[1];
          if (pos + (long) count * objectRefSize > offsetTableOffset) {
            throw new IOException("binary plist array out of bounds");
          }
          take((long) count * objectRefSize);
          List<Object> arr = new ArrayList<>(Math.min(count, 1024));
          for (int i = 0; i < count; i++) {
            int ref = (int) readUnsignedIntBe(data, pos + i * objectRefSize, objectRefSize);
            arr.add(readObject(ref, depth + 1));
          }
          yield arr;
        }
        case 0xd -> {
          long[] lenAndPos = readLength(off, info);
          int count = checkCount(lenAndPos[0]);
          int pos = (int) lenAndPos[1];
          long refsBytes = (long) count * 2 * objectRefSize;
          if (pos + refsBytes > offsetTableOffset) {
            throw new IOException("binary plist dict out of bounds");
          }
          take(refsBytes);
          Map<String, Object> map = new LinkedHashMap<>();
          int valBase = pos + count * objectRefSize;
          for (int i = 0; i < count; i++) {
            int keyRef = (int) readUnsignedIntBe(data, pos + i * objectRefSize, objectRefSize);
            int valRef = (int) readUnsignedIntBe(data, valBase + i * objectRefSize, objectRefSize);
            Object k = readObject(keyRef, depth + 1);
            Object v = readObject(valRef, depth + 1);
            if (k instanceof String key) map.put(key, v);
          }
          yield map;
        }
        default -> throw new IOException("unsupported binary plist object marker: 0x" + Integer.toHexString(marker));
      };
    }

    private long[] readLength(int off, int info) throws IOException {
      if (info != 0x0f) return new long[] {info, off + 1};
      if (off + 2 > offsetTableOffset) throw new IOException("binary plist extended length out of bounds");
      int lenMarker = data[off + 1] & 0xff;
      if ((lenMarker >>> 4) != 0x1) {
        throw new IOException("binary plist extended length is not an int");
      }
      int byteCount = 1 << (lenMarker & 0x0f);
      if (byteCount > 8 || off + 2 + byteCount > offsetTableOffset) {
        throw new IOException("binary plist extended length integer out of bounds");
      }
      long len = readUnsignedIntBe(data, off + 2, byteCount);
      return new long[] {len, off + 2 + byteCount};
    }

    private static int checkCount(long n) throws IOException {
      if (n < 0 || n > MAX_PLIST_BYTES) throw new IOException("binary plist length out of bounds: " + n);
      return (int) n;
    }
  }

  // ------------------------------------------------------------------ Binary helpers

  private static int readIntBe(byte[] b, int off) {
    return ((b[off] & 0xff) << 24) | ((b[off + 1] & 0xff) << 16) | ((b[off + 2] & 0xff) << 8) | (b[off + 3] & 0xff);
  }

  private static int readIntLe(byte[] b, int off) {
    return (b[off] & 0xff) | ((b[off + 1] & 0xff) << 8) | ((b[off + 2] & 0xff) << 16) | ((b[off + 3] & 0xff) << 24);
  }

  private static long readLongBe(byte[] b, int off) {
    return (Integer.toUnsignedLong(readIntBe(b, off)) << 32) | Integer.toUnsignedLong(readIntBe(b, off + 4));
  }

  private static long readLongLe(byte[] b, int off) {
    return Integer.toUnsignedLong(readIntLe(b, off)) | (Integer.toUnsignedLong(readIntLe(b, off + 4)) << 32);
  }

  private static long readUnsignedIntBe(byte[] b, int off, int len) {
    long v = 0;
    for (int i = 0; i < len; i++) v = (v << 8) | (b[off + i] & 0xffL);
    return v;
  }

  private static long readSignedIntBe(byte[] b, int off, int len) {
    if (len == 8) return readLongBe(b, off);
    if (len == 16) {
      // Binary plist 128-bit signed integers are rare; take low 64 bits.
      return readLongBe(b, off + 8);
    }
    return readUnsignedIntBe(b, off, len);
  }
}
