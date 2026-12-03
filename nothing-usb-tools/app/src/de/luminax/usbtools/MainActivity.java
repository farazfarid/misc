package de.luminax.usbtools;

import android.app.Activity;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.text.InputType;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.Button;
import android.widget.EditText;
import android.widget.GridLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.Switch;
import android.widget.TextView;
import android.widget.Toast;
import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** Stream-Deck fuer den Computer: schickt Tasten ueber die USB-Tastatur des Moduls. */
public class MainActivity extends Activity {
  private final ExecutorService bg = Executors.newSingleThreadExecutor();
  private LinearLayout root;
  private float dp;

  private static final int BG = Color.rgb(12, 12, 12);
  private static final int CARD = Color.rgb(30, 30, 30);
  private static final int RED = Color.rgb(215, 25, 33);

  @Override protected void onCreate(Bundle b) {
    super.onCreate(b);
    dp = getResources().getDisplayMetrics().density;
    ScrollView sv = new ScrollView(this);
    sv.setBackgroundColor(BG);
    root = new LinearLayout(this);
    root.setOrientation(LinearLayout.VERTICAL);
    int p = px(16);
    root.setPadding(p, px(40), p, p);
    sv.addView(root);
    setContentView(sv);

    TextView title = new TextView(this);
    title.setText("USB Tools");
    title.setTextColor(Color.WHITE);
    title.setTextSize(28);
    title.setTypeface(Typeface.MONOSPACE, Typeface.BOLD);
    root.addView(title);
    TextView sub = new TextView(this);
    sub.setText("Tastatur und Mikrofon für den Computer am Kabel");
    sub.setTextColor(Color.GRAY);
    sub.setPadding(0, 0, 0, px(8));
    root.addView(sub);

    section("Mac");
    grid(new String[][] {
      {"Spotlight", "key cmd+space"}, {"App wechseln", "key cmd+tab"}, {"Mission Control", "key ctrl+up"},
      {"Screenshot", "key cmd+shift+4"}, {"Kopieren", "key cmd+c"}, {"Einfügen", "key cmd+v"},
      {"Rückgängig", "key cmd+z"}, {"Enter", "key enter"}, {"Esc", "key esc"},
      {"Teams Mikro", "key cmd+shift+m"}, {"Zoom Mikro", "key cmd+shift+a"}, {"Mac sperren", "key ctrl+cmd+q"},
    });

    section("Medien");
    grid(new String[][] {
      {"⏮", "media prev"}, {"⏯", "media playpause"}, {"⏭", "media next"},
      {"🔉", "media voldown"}, {"🔇", "media mute"}, {"🔊", "media volup"},
    });

    section("Text tippen");
    final EditText et = new EditText(this);
    et.setHint("Text, der am Computer getippt wird");
    et.setTextColor(Color.WHITE);
    et.setHintTextColor(Color.GRAY);
    et.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_MULTI_LINE);
    root.addView(et);
    LinearLayout row = new LinearLayout(this);
    Button send = button("Tippen", RED);
    send.setOnClickListener(v -> run("type " + quote(et.getText().toString()), null));
    Button sendEnter = button("Tippen + Enter", CARD);
    sendEnter.setOnClickListener(v -> run("type " + quote(et.getText().toString() + "\n"), null));
    row.addView(send, new LinearLayout.LayoutParams(0, px(52), 1));
    row.addView(sendEnter, new LinearLayout.LayoutParams(0, px(52), 1));
    root.addView(row);

    section("Automatik");
    final Map<String, String> cfg = new HashMap<>();
    final LinearLayout switches = new LinearLayout(this);
    switches.setOrientation(LinearLayout.VERTICAL);
    root.addView(switches);
    bg.execute(() -> {
      String out = sh("usbtools config");
      for (String l : out.split("\n")) {
        int i = l.indexOf('=');
        if (i > 0 && !l.startsWith("#")) cfg.put(l.substring(0, i).trim(), l.substring(i + 1).trim());
      }
      runOnUiThread(() -> {
        toggle(switches, cfg, "AUTO_KBD", "Tastatur automatisch");
        toggle(switches, cfg, "AUTO_MIC", "Mikrofon automatisch");
        toggle(switches, cfg, "AUTO_WEBCAM", "Webcam-Modus beim Anstecken");
        toggle(switches, cfg, "CHARGE_LIMIT", "Nur bis 80 % laden");
        if (cfg.isEmpty()) {
          TextView t = new TextView(this);
          t.setText("Kein Root-Zugriff oder Modul fehlt. In Magisk Root für USB Tools erlauben.");
          t.setTextColor(RED);
          switches.addView(t);
        }
      });
    });

    section("Mikrofon-Quelle");
    grid(new String[][] {
      {"Natürlich", "set MIC_SOURCE unprocessed && usbtools mic stop"},
      {"Video", "set MIC_SOURCE camcorder && usbtools mic stop"},
      {"Rauschfilter", "set MIC_SOURCE mic && usbtools mic stop"},
    });
  }

  private void toggle(LinearLayout parent, Map<String, String> cfg, String key, String label) {
    if (!cfg.containsKey(key)) return;
    Switch s = new Switch(this);
    s.setText(label);
    s.setTextColor(Color.WHITE);
    s.setTextSize(16);
    s.setPadding(0, px(10), 0, px(10));
    s.setChecked("1".equals(cfg.get(key)));
    s.setOnCheckedChangeListener((v, on) -> run("set " + key + " " + (on ? 1 : 0)
        + (key.equals("AUTO_MIC") && !on ? " && usbtools mic stop" : ""), null));
    parent.addView(s);
  }

  private void section(String name) {
    TextView t = new TextView(this);
    t.setText(name.toUpperCase());
    t.setTextColor(Color.GRAY);
    t.setTypeface(Typeface.MONOSPACE);
    t.setLetterSpacing(0.1f);
    t.setPadding(0, px(20), 0, px(6));
    root.addView(t);
  }

  private void grid(String[][] items) {
    GridLayout g = new GridLayout(this);
    g.setColumnCount(3);
    for (String[] it : items) {
      Button bt = button(it[0], CARD);
      final String cmd = it[1];
      bt.setOnClickListener(v -> run(cmd, it[0]));
      GridLayout.LayoutParams lp = new GridLayout.LayoutParams(
          GridLayout.spec(GridLayout.UNDEFINED, 1f), GridLayout.spec(GridLayout.UNDEFINED, 1f));
      lp.width = 0;
      lp.height = px(64);
      lp.setMargins(px(3), px(3), px(3), px(3));
      g.addView(bt, lp);
    }
    root.addView(g, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT,
        ViewGroup.LayoutParams.WRAP_CONTENT));
  }

  private Button button(String label, int color) {
    Button b = new Button(this);
    b.setText(label);
    b.setAllCaps(false);
    b.setTextColor(Color.WHITE);
    b.setTextSize(label.length() <= 2 ? 22 : 14);
    GradientDrawable d = new GradientDrawable();
    d.setColor(color);
    d.setCornerRadius(px(14));
    b.setBackground(d);
    b.setGravity(Gravity.CENTER);
    return b;
  }

  private void run(String args, String label) {
    bg.execute(() -> {
      String err = sh("usbtools " + args);
      if (err.contains("hidg0") || err.contains("not found") || err.contains("denied")) {
        runOnUiThread(() -> Toast.makeText(this, "Fehler: " + err.trim(), Toast.LENGTH_LONG).show());
      }
    });
    View v = getCurrentFocus();
    if (v != null) v.performHapticFeedback(1);
  }

  private static String quote(String s) {
    return "'" + s.replace("'", "'\\''") + "'";
  }

  private static String sh(String cmd) {
    StringBuilder sb = new StringBuilder();
    try {
      Process p = new ProcessBuilder("su", "-c", cmd).redirectErrorStream(true).start();
      BufferedReader r = new BufferedReader(new InputStreamReader(p.getInputStream()));
      String l;
      while ((l = r.readLine()) != null) sb.append(l).append('\n');
      p.waitFor();
    } catch (Exception e) {
      sb.append(e.toString());
    }
    return sb.toString();
  }

  private int px(int v) { return Math.round(v * dp); }
}
