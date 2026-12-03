// MicPipe: liest das Handy-Mikrofon (48 kHz, Stereo, 16 Bit) und schreibt rohe PCM-Daten
// nach stdout. Laeuft per app_process als root, ohne App-Installation.
//   app_process -Djava.class.path=/path/micpipe.dex / MicPipe [mic|camcorder|voice]
import android.media.AudioFormat;
import android.media.AudioRecord;
import android.media.MediaRecorder;
import java.io.FileOutputStream;
import java.io.FileDescriptor;

public class MicPipe {
  public static void main(String[] args) throws Exception {
    int src = MediaRecorder.AudioSource.MIC;
    if (args.length > 0) {
      if (args[0].equals("camcorder")) src = MediaRecorder.AudioSource.CAMCORDER;
      else if (args[0].equals("voice")) src = MediaRecorder.AudioSource.VOICE_COMMUNICATION;
      else if (args[0].equals("unprocessed")) src = MediaRecorder.AudioSource.UNPROCESSED;
    }
    int rate = 48000;
    int cfg = AudioFormat.CHANNEL_IN_STEREO;
    int fmt = AudioFormat.ENCODING_PCM_16BIT;
    int min = AudioRecord.getMinBufferSize(rate, cfg, fmt);
    AudioRecord rec = new AudioRecord(src, rate, cfg, fmt, Math.max(min, 19200) * 2);
    if (rec.getState() != AudioRecord.STATE_INITIALIZED) {
      System.err.println("MicPipe: AudioRecord init failed");
      System.exit(1);
    }
    rec.startRecording();
    System.err.println("MicPipe: recording, source=" + src);
    FileOutputStream out = new FileOutputStream(FileDescriptor.out);
    byte[] buf = new byte[1920]; // 10 ms
    while (true) {
      int n = rec.read(buf, 0, buf.length);
      if (n > 0) out.write(buf, 0, n);
      else if (n < 0) { System.err.println("MicPipe: read error " + n); break; }
    }
    rec.stop();
    rec.release();
  }
}
