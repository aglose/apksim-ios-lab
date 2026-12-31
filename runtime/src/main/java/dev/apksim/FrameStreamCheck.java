package dev.apksim;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.OutputStream;

/**
 * scripts/check-stream-still.sh: which frames a {@link FrameStream} subscriber's writer sends when it has not taken the
 * last video frame yet as a settled screen's still comes. The writer starts only once everything is offered, so each
 * order is forced, not hoped for. Exits 1 on any failure.
 */
public final class FrameStreamCheck {
  private static int failed;

  private static void check(String want, String got, String what) {
    boolean ok = want.equals(got);
    System.out.println((ok ? "ok: " : "FAIL: ") + what + (ok ? "" : " (sent \"" + got + "\", wanted \"" + want + "\")"));
    if (!ok) failed++;
  }

  private static final ByteArrayOutputStream OUT = new ByteArrayOutputStream();

  private static FrameStream.Subscriber viewer(OutputStream out) {
    OUT.reset();
    return new FrameStream.Subscriber(new DataOutputStream(out), "h264", false, true, 4000);
  }

  private static FrameStream.Frame frame(char name) {
    return new FrameStream.Frame(new byte[] {(byte) name}, 2, 2, 0, 0, name == 'K');
  }

  /** As the encoder thread does: the count first, then the offer. */
  private static void video(FrameStream.Subscriber s, char name) {
    FrameStream.videoSeq++;
    s.offer(frame(name));
  }

  /** Runs the writer until it has nothing more to send: the frames' names, in the order sent. */
  private static String sent(FrameStream.Subscriber s) throws Exception {
    Thread t = new Thread(() -> {
      try {
        s.run();
      } catch (InterruptedException e) {
        // done
      }
    }, "apksim-frame-stream-check");
    t.start();
    long end = System.nanoTime() + 5_000_000_000L;
    while (t.isAlive() && t.getState() != Thread.State.WAITING && System.nanoTime() < end) Thread.sleep(1);
    s.close();
    t.join(5000);
    StringBuilder names = new StringBuilder();
    DataInputStream in = new DataInputStream(new ByteArrayInputStream(OUT.toByteArray()));
    while (in.available() > 0) {
      byte[] f = new byte[in.readInt()];
      in.readFully(f);
      names.append((char) f[20]);
    }
    return names.toString();
  }

  public static void main(String[] args) throws Exception {
    FrameStream.Subscriber s = viewer(OUT);
    video(s, 'K');
    video(s, 'r');
    s.offerStill(frame('S'), FrameStream.videoSeq);
    check("KrS", sent(s), "a still that comes before the last refinement was taken is sent after it");

    s = viewer(OUT);
    video(s, 'K');
    s.offerStill(frame('S'), FrameStream.videoSeq);
    s.offerStill(frame('T'), FrameStream.videoSeq);
    check("KT", sent(s), "one still waits, the newest");

    s = viewer(OUT);
    video(s, 'K');
    s.offerStill(frame('S'), FrameStream.videoSeq);
    video(s, 'd');
    check("Kd", sent(s), "a newer video frame voids a waiting still");

    s = viewer(OUT);
    video(s, 'K');
    long old = FrameStream.videoSeq;
    video(s, 'd');
    s.offerStill(frame('S'), old);
    check("Kd", sent(s), "a still of older pixels than the last video frame is refused");

    s = viewer(OUT);
    video(s, 'K');
    s.offerStill(frame('S'), FrameStream.videoSeq);
    for (int i = 0; i < 200; i++) video(s, 'd');
    s.offerStill(frame('T'), FrameStream.videoSeq);
    check("", sent(s), "a queue that overflowed drops the waiting still, and none is taken until a keyframe");

    s = viewer(OUT);
    s.offerStill(frame('S'), FrameStream.videoSeq);
    video(s, 'K');
    s.offerStill(frame('T'), FrameStream.videoSeq);
    check("KT", sent(s), "no still before the first keyframe, one after it");

    s = viewer(OUT);
    video(s, 'K');
    s.offerStill(frame('S'), FrameStream.videoSeq);
    s.close();
    s.offerStill(frame('T'), FrameStream.videoSeq);
    check("", sent(s), "a viewer that left is sent nothing");
    System.exit(failed == 0 ? 0 : 1);
  }
}
