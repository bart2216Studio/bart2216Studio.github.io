$src = @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

public class EyeForm : Form
{
    const int COLS = 160, ROWS = 45, CW = 6, CH = 12;
    const int FW = COLS * CW, FH = ROWS * CH, AW = 10 * CW;
    const string RAMP = " .:-=+*#%@";
    int[] chs = new int[COLS * ROWS];
    int[] cols = new int[COLS * ROWS];
    int[] ap, fp = new int[FW * FH];
    Bitmap frameBmp = new Bitmap(FW, FH, PixelFormat.Format32bppRgb);
    Random rnd = new Random();
    double yaw, pitch, pupil = 1.0, blinkPhase = -1, nextBlink = 2.0, lastMoveT;
    int glitchLeft, frame;
    Point lastP;
    DateTime t0 = DateTime.Now;
    System.Windows.Forms.Timer timer = new System.Windows.Forms.Timer();

    public EyeForm()
    {
        Text = "Eye - Crimson";
        BackColor = Color.Black;
        FormBorderStyle = FormBorderStyle.FixedSingle;
        MaximizeBox = false;
        StartPosition = FormStartPosition.CenterScreen;
        ClientSize = new Size(FW, FH);
        DoubleBuffered = true;
        KeyPreview = true;
        KeyDown += delegate(object s, KeyEventArgs e) { if (e.KeyCode == Keys.Escape) Close(); };
        MouseDown += delegate(object s, MouseEventArgs e) { glitchLeft = 12; };
        BuildAtlas();
        timer.Interval = 16;
        timer.Tick += Step;
        timer.Start();
    }

    void BuildAtlas()
    {
        Bitmap atlas = new Bitmap(AW, 18 * CH, PixelFormat.Format32bppArgb);
        using (Graphics g = Graphics.FromImage(atlas))
        {
            g.Clear(Color.Black);
            g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
            Font f = new Font("Consolas", 11f, FontStyle.Bold, GraphicsUnit.Pixel);
            if (f.Name != "Consolas") f = new Font("Courier New", 11f, FontStyle.Bold, GraphicsUnit.Pixel);
            StringFormat sf = StringFormat.GenericTypographic;
            for (int hue = 0; hue < 3; hue++)
                for (int lv = 0; lv < 6; lv++)
                {
                    double k = (lv + 1) / 6.0;
                    Color col;
                    if (hue == 0) col = Color.FromArgb((int)(245 * k), (int)(238 * k), (int)(238 * k));
                    else if (hue == 1) col = Color.FromArgb((int)(240 * k), (int)(18 * k), (int)(45 * k));
                    else col = Color.FromArgb(0, (int)(235 * k), (int)(235 * k));
                    using (SolidBrush br = new SolidBrush(col))
                        for (int c = 1; c < 10; c++)
                            g.DrawString(RAMP[c].ToString(), f, br, new PointF(c * CW, (hue * 6 + lv) * CH), sf);
                }
        }
        BitmapData bd = atlas.LockBits(new Rectangle(0, 0, AW, 18 * CH), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        ap = new int[AW * 18 * CH];
        Marshal.Copy(bd.Scan0, ap, 0, ap.Length);
        atlas.UnlockBits(bd);
        atlas.Dispose();
    }

    static double Clamp(double v, double a, double b) { return v < a ? a : (v > b ? b : v); }

    static double H(int a, int b, int c)
    {
        unchecked
        {
            uint h = (uint)(a * 374761393 + b * 668265263 + c * 1274126177);
            h = (h ^ (h >> 13)) * 1274126177u;
            h ^= h >> 16;
            return (h & 0xFFFFFF) / 16777216.0;
        }
    }

    void Step(object sender, EventArgs ev)
    {
        frame++;
        double t = (DateTime.Now - t0).TotalSeconds;
        Point p = Cursor.Position;
        Point c0 = PointToScreen(new Point(FW / 2, FH / 2));
        if (Math.Abs(p.X - lastP.X) + Math.Abs(p.Y - lastP.Y) > 2) { lastP = p; lastMoveT = t; }
        double dx = p.X - c0.X, dy = p.Y - c0.Y;
        double tyaw = Clamp(dx / 700.0, -1, 1) * 0.95;
        double tpitch = Clamp(dy / 450.0, -1, 1) * 0.9;
        if (t - lastMoveT > 3.0)
        {
            tyaw = 0.6 * Math.Sin(t * 0.8);
            tpitch = 0.3 * Math.Sin(t * 1.3 + 1.0);
        }
        double dist = Math.Sqrt(dx * dx + dy * dy);
        double tpupil = 1.3 - 0.6 * Math.Min(1.0, dist / 500.0) + 0.06 * Math.Sin(t * 2.0);
        yaw += (tyaw - yaw) * 0.18;
        pitch += (tpitch - pitch) * 0.18;
        pupil += (tpupil - pupil) * 0.12;

        if (blinkPhase < 0) { if (t > nextBlink) blinkPhase = 0; }
        else
        {
            blinkPhase += 0.09;
            if (blinkPhase >= 1)
            {
                blinkPhase = -1;
                nextBlink = t + 1.5 + rnd.NextDouble() * 4.5;
                if (rnd.NextDouble() < 0.25) nextBlink = t + 0.2;
            }
        }
        double open = blinkPhase < 0 ? 1.0 : 1.0 - Math.Sin(blinkPhase * Math.PI);
        double lid = open * (0.95 + 0.04 * Math.Sin(t * 0.7));
        lid *= 1.0 - 0.18 * Math.Max(0.0, pitch);
        lid += 0.05 * Math.Max(0.0, -pitch) * open;

        if (glitchLeft > 0) glitchLeft--;
        else if (rnd.NextDouble() < 0.012) glitchLeft = 4 + rnd.Next(8);

        Render(t, lid);
        Compose();
        Invalidate();
    }

    void Render(double t, double lid)
    {
        double asp = (double)FH / FW;
        double sxs = 1.0 - 0.30 * Math.Abs(yaw) / 0.95;
        double icx = Math.Sin(yaw) * 0.50, icy = Math.Sin(pitch) * 0.20;
        double R = 0.31, pr = 0.115 * pupil;
        int fr = frame >> 3;
        for (int r = 0; r < ROWS; r++)
            for (int c = 0; c < COLS; c++)
            {
                double px = (c + 0.5) / COLS * 2 - 1, py = ((r + 0.5) / ROWS * 2 - 1) * asp;
                double xn = px / 0.93, axn = Math.Abs(xn);
                double b = 0, de = 0, d = 0, up = 0, lo = 0;
                int hue = 0;
                bool inside = false;
                if (axn < 1)
                {
                    double w = Math.Pow(1 - xn * xn, 0.75);
                    up = 0.50 * lid * w; lo = 0.36 * lid * w;
                    if (py > -up && py < lo) { inside = true; de = Math.Min(py + up, lo - py); }
                    else d = py <= -up ? -up - py : py - lo;
                }
                else d = Math.Sqrt((Math.Abs(px) - 0.93) * (Math.Abs(px) - 0.93) + py * py);

                if (!inside)
                {
                    double n = H(c, r, fr);
                    if (d < 0.03) b = 0.85 + 0.15 * n;
                    else if (d > 0.075 && d < 0.10 && py < 0 && axn < 1.05) b = 0.45 + 0.3 * n;
                    else
                    {
                        double dens = 0.16 * Math.Exp(-d * 6.0);
                        if (n < dens) { b = 0.12 + 0.45 * H(r, c, 5); if (H(c, r, 9) < 0.14) hue = 1; }
                    }
                }
                else
                {
                    double dxI = (px - icx) / sxs, dyI = py - icy;
                    double dI = Math.Sqrt(dxI * dxI + dyI * dyI);
                    double nx = px / 0.93, ny = py / 0.50;
                    double rr = Math.Min(1.0, nx * nx + ny * ny * 0.5);
                    double sph = Math.Sqrt(Math.Max(0.0, 1.0 - rr * 0.75));
                    double shadow = 0.5 + 0.5 * Math.Min(1.0, (py + up) / 0.12);
                    double lidSh = 0.35 + 0.65 * Math.Min(1.0, de / 0.08);
                    if (de < 0.028) b = 0.95;
                    else if (dI < pr)
                    {
                        b = 0.03;
                        double hx = px - (icx - 0.05), hy = py - (icy - 0.045);
                        if (hx * hx + hy * hy < 0.0005) b = 1.0;
                        else if (H(c, r, fr + 3) < 0.08) b = 0.2;
                    }
                    else if (dI < R)
                    {
                        double t2 = (dI - pr) / (R - pr);
                        double ang = Math.Atan2(dyI, dxI);
                        double fib = 0.5 + 0.5 * Math.Sin(ang * 34.0 + 2.2 * Math.Sin(ang * 5.0 + t * 0.4));
                        b = (0.42 + 0.55 * fib) * (1.0 - 0.25 * t2);
                        if (t2 < 0.12) b *= 0.4 + t2 * 5.0;
                        if (t2 > 0.80) b *= 1.0 - (t2 - 0.80) / 0.20 * 0.9;
                        hue = 1;
                        if (fib > 0.9 && t2 > 0.15 && t2 < 0.7) hue = 0;
                        b *= shadow * (0.6 + 0.4 * sph);
                    }
                    else
                    {
                        b = (0.08 + 0.42 * sph * lidSh) * shadow;
                        if (axn > 0.72 && H(c, r, 11) < 0.45) hue = 1;
                        else if (dI < 0.55 && H(c, r, 13) > 0.95) { hue = 1; b = Math.Min(1.0, b + 0.2); }
                        if (dI < R + 0.035) b *= 0.5;
                    }
                }
                b = Clamp(b + (H(c, r, fr + 17) - 0.5) * 0.10, 0, 1);
                int ci = b < 0.07 ? 0 : (int)(b * 9.99);
                if (ci > 9) ci = 9;
                int lv = (int)(b * 5.99);
                if (lv > 5) lv = 5;
                chs[r * COLS + c] = ci;
                cols[r * COLS + c] = hue * 6 + lv;
            }

        if (glitchLeft > 0)
        {
            int[] t1 = new int[COLS], t2 = new int[COLS];
            for (int r = 0; r < ROWS; r++)
            {
                if (rnd.NextDouble() > 0.2) continue;
                int s = rnd.Next(-9, 10);
                for (int c = 0; c < COLS; c++)
                {
                    int sc = ((c - s) % COLS + COLS) % COLS;
                    t1[c] = chs[r * COLS + sc]; t2[c] = cols[r * COLS + sc];
                }
                for (int c = 0; c < COLS; c++) { chs[r * COLS + c] = t1[c]; cols[r * COLS + c] = t2[c]; }
            }
            for (int i = 0; i < chs.Length; i++)
                if (chs[i] > 4 && rnd.NextDouble() < 0.08) cols[i] = 12 + (cols[i] % 6);
        }
    }

    void Compose()
    {
        Array.Clear(fp, 0, fp.Length);
        for (int r = 0; r < ROWS; r++)
            for (int c = 0; c < COLS; c++)
            {
                int i = r * COLS + c, ci = chs[i];
                if (ci == 0) continue;
                int sx0 = ci * CW, sy0 = cols[i] * CH;
                for (int y = 0; y < CH; y++)
                    Array.Copy(ap, (sy0 + y) * AW + sx0, fp, (r * CH + y) * FW + c * CW, CW);
            }
        BitmapData bd = frameBmp.LockBits(new Rectangle(0, 0, FW, FH), ImageLockMode.WriteOnly, PixelFormat.Format32bppRgb);
        Marshal.Copy(fp, 0, bd.Scan0, fp.Length);
        frameBmp.UnlockBits(bd);
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        e.Graphics.DrawImageUnscaled(frameBmp, 0, 0);
    }
}

public static class EyeApp
{
    public static void Go()
    {
        Thread th = new Thread(delegate()
        {
            Application.EnableVisualStyles();
            Application.Run(new EyeForm());
        });
        th.SetApartmentState(ApartmentState.STA);
        th.Start();
        th.Join();
    }
}
'@
Add-Type -TypeDefinition $src -ReferencedAssemblies System.Windows.Forms,System.Drawing
[EyeApp]::Go()
