using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

// Flat AI image -> 32x32 pixel atlas.
// Removes background (alpha or chroma), finds objects per grid cell,
// downsamples with area averaging + hard alpha, writes an atlas of cell x cell sprites.
public static class SpriteProc
{
    static int[] Load(string path, out int w, out int h)
    {
        using (var src = new Bitmap(path))
        {
            w = src.Width; h = src.Height;
            var bmp = new Bitmap(w, h, PixelFormat.Format32bppArgb);
            using (var g = Graphics.FromImage(bmp)) g.DrawImage(src, 0, 0, w, h);
            var d = bmp.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
            var px = new int[w * h];
            Marshal.Copy(d.Scan0, px, 0, px.Length);
            bmp.UnlockBits(d); bmp.Dispose();
            return px;
        }
    }

    static void Save(int[] px, int w, int h, string path)
    {
        var bmp = new Bitmap(w, h, PixelFormat.Format32bppArgb);
        var d = bmp.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
        Marshal.Copy(px, 0, d.Scan0, px.Length);
        bmp.UnlockBits(d);
        bmp.Save(path, ImageFormat.Png);
        bmp.Dispose();
    }

    // returns float alpha mask 0..1 and fills colors (straight)
    static float[] Mask(int[] px, int w, int h)
    {
        var m = new float[w * h];
        int c0 = px[0];
        bool transparent = ((c0 >> 24) & 255) < 16;
        if (transparent)
        {
            for (int i = 0; i < px.Length; i++) m[i] = ((px[i] >> 24) & 255) / 255f;
            return m;
        }
        // chroma: average the 4 corners
        int[] cs = { px[0], px[w - 1], px[(h - 1) * w], px[h * w - 1] };
        float br = 0, bg = 0, bb = 0;
        foreach (var c in cs) { br += (c >> 16) & 255; bg += (c >> 8) & 255; bb += c & 255; }
        br /= 4; bg /= 4; bb /= 4;
        for (int i = 0; i < px.Length; i++)
        {
            int c = px[i];
            float dr = ((c >> 16) & 255) - br, dg = ((c >> 8) & 255) - bg, db = (c & 255) - bb;
            float dist = (float)Math.Sqrt(dr * dr + dg * dg + db * db);
            float a = (dist - 50f) / 70f;
            m[i] = a < 0 ? 0 : (a > 1 ? 1 : a);
        }
        return m;
    }

    // Area-average downsample of region (sx,sy,sw,sh) into dst rect (dx,dy,dw,dh) of atlas.
    static void Blit(int[] px, float[] m, int w, int h, double sx, double sy, double sw, double sh,
                     int[] dst, int dW, int dx, int dy, int dw, int dh, int cellX, int cellY, int cell)
    {
        for (int ty = 0; ty < dh; ty++)
            for (int tx = 0; tx < dw; tx++)
            {
                int ox = dx + tx, oy = dy + ty;
                if (ox < 0 || oy < 0 || ox >= cell || oy >= cell) continue;
                double x0 = sx + tx * sw / dw, x1 = sx + (tx + 1) * sw / dw;
                double y0 = sy + ty * sh / dh, y1 = sy + (ty + 1) * sh / dh;
                double ar = 0, ag = 0, ab = 0, aa = 0, cnt = 0;
                for (int y = (int)Math.Floor(y0); y < (int)Math.Ceiling(y1); y++)
                {
                    if (y < 0 || y >= h) continue;
                    for (int x = (int)Math.Floor(x0); x < (int)Math.Ceiling(x1); x++)
                    {
                        if (x < 0 || x >= w) continue;
                        int c = px[y * w + x]; double a = m[y * w + x];
                        ar += ((c >> 16) & 255) * a; ag += ((c >> 8) & 255) * a; ab += (c & 255) * a; aa += a; cnt++;
                    }
                }
                if (cnt == 0) continue;
                double alpha = aa / cnt;
                if (alpha < 0.5) continue;
                int r = (int)(ar / aa), g = (int)(ag / aa), b = (int)(ab / aa);
                dst[(cellY * cell + oy) * dW + cellX * cell + ox] = (255 << 24) | (r << 16) | (g << 8) | b;
            }
    }

    // Extract dominant flat colors from a source region.
    static List<int> Palette(int[] px, float[] m, int w, int x0, int y0, int x1, int y1, int K)
    {
        var hist = new Dictionary<int, int>(); var sum = new Dictionary<int, long[]>();
        int total = 0;
        for (int y = y0; y <= y1; y++)
            for (int x = x0; x <= x1; x++)
            {
                int i = y * w + x; if (m[i] < 0.95f) continue;
                int c = px[i]; int r = (c >> 16) & 255, g = (c >> 8) & 255, b = c & 255;
                int key = ((r >> 3) << 10) | ((g >> 3) << 5) | (b >> 3);
                int n; hist.TryGetValue(key, out n); hist[key] = n + 1;
                long[] s; if (!sum.TryGetValue(key, out s)) { s = new long[3]; sum[key] = s; }
                s[0] += r; s[1] += g; s[2] += b; total++;
            }
        var keys = new List<int>(hist.Keys);
        keys.Sort((a, b) => hist[b].CompareTo(hist[a]));
        var pal = new List<int>();
        foreach (var k in keys)
        {
            if (hist[k] < total * 0.0015) break;
            var s = sum[k]; int n = hist[k];
            int r = (int)(s[0] / n), g = (int)(s[1] / n), b = (int)(s[2] / n);
            bool far = true;
            foreach (var p in pal)
            {
                int dr = ((p >> 16) & 255) - r, dg = ((p >> 8) & 255) - g, db = (p & 255) - b;
                if (dr * dr + dg * dg + db * db < 22 * 22) { far = false; break; }
            }
            if (far) pal.Add((r << 16) | (g << 8) | b);
            if (pal.Count >= K) break;
        }
        return pal;
    }

    static void Snap(int[] dst, int dW, int ox, int oy, int sw, int sh, List<int> pal)
    {
        if (pal.Count == 0) return;
        for (int y = oy; y < oy + sh; y++)
            for (int x = ox; x < ox + sw; x++)
            {
                int c = dst[y * dW + x]; if (((c >> 24) & 255) == 0) continue;
                int r = (c >> 16) & 255, g = (c >> 8) & 255, b = c & 255;
                int best = 0; int bd = int.MaxValue;
                foreach (var p in pal)
                {
                    int dr = ((p >> 16) & 255) - r, dg = ((p >> 8) & 255) - g, db = (p & 255) - b;
                    int d = dr * dr * 3 + dg * dg * 4 + db * db * 2;
                    if (d < bd) { bd = d; best = p; }
                }
                dst[y * dW + x] = (255 << 24) | best;
            }
    }

    // mode: "each" = fit each sprite to cell; "row" = uniform scale per row (except last column if lastFree);
    // "all" = uniform scale for whole sheet. anchor: "center" or "bottom".
    public static string Sheet(string inPath, string outPath, int rows, int cols, int cell, string mode, string anchor, bool lastFree, int pad)
    {
        int w, h; var px = Load(inPath, out w, out h);
        var m = Mask(px, w, h);
        // connected components on binary mask
        var lab = new int[w * h];
        var boxes = new Dictionary<int, int[]>(); // cellIndex -> minx,miny,maxx,maxy
        var stack = new int[w * h];
        int minArea = (w * h) / 20000;
        var log = new System.Text.StringBuilder();
        for (int i = 0; i < w * h; i++)
        {
            if (lab[i] != 0 || m[i] < 0.5f) continue;
            int sp = 0; stack[sp++] = i; lab[i] = 1;
            int mnx = w, mny = h, mxx = 0, mxy = 0, area = 0; long sxs = 0, sys = 0;
            while (sp > 0)
            {
                int p = stack[--sp]; int x = p % w, y = p / w; area++; sxs += x; sys += y;
                if (x < mnx) mnx = x; if (x > mxx) mxx = x; if (y < mny) mny = y; if (y > mxy) mxy = y;
                if (x > 0 && lab[p - 1] == 0 && m[p - 1] >= 0.5f) { lab[p - 1] = 1; stack[sp++] = p - 1; }
                if (x < w - 1 && lab[p + 1] == 0 && m[p + 1] >= 0.5f) { lab[p + 1] = 1; stack[sp++] = p + 1; }
                if (y > 0 && lab[p - w] == 0 && m[p - w] >= 0.5f) { lab[p - w] = 1; stack[sp++] = p - w; }
                if (y < h - 1 && lab[p + w] == 0 && m[p + w] >= 0.5f) { lab[p + w] = 1; stack[sp++] = p + w; }
            }
            if (area < minArea) continue;
            int cx = (int)(sxs / area), cy = (int)(sys / area);
            int col = Math.Min(cols - 1, cx * cols / w), row = Math.Min(rows - 1, cy * rows / h);
            int k = row * cols + col;
            int[] b;
            if (!boxes.TryGetValue(k, out b)) { b = new[] { mnx, mny, mxx, mxy }; boxes[k] = b; }
            else { b[0] = Math.Min(b[0], mnx); b[1] = Math.Min(b[1], mny); b[2] = Math.Max(b[2], mxx); b[3] = Math.Max(b[3], mxy); }
        }
        int aw = cols * cell, ah = rows * cell;
        var dst = new int[aw * ah];
        int avail = cell - pad * 2;
        // scale per group
        Func<int, int, double> scaleFor = (r, c) =>
        {
            double mx = 1;
            foreach (var kv in boxes)
            {
                int rr = kv.Key / cols, cc = kv.Key % cols;
                bool inGroup;
                if (mode == "each") inGroup = (rr == r && cc == c);
                else if (mode == "row") inGroup = (rr == r) && (lastFree ? (c == cols - 1 ? cc == c : cc != cols - 1) : true);
                else inGroup = lastFree ? (c == cols - 1 ? cc == c : cc != cols - 1) : true;
                if (!inGroup) continue;
                var b = kv.Value; mx = Math.Max(mx, Math.Max(b[2] - b[0] + 1, b[3] - b[1] + 1));
            }
            return avail / mx;
        };
        for (int r = 0; r < rows; r++)
            for (int c = 0; c < cols; c++)
            {
                int k = r * cols + c; int[] b;
                if (!boxes.TryGetValue(k, out b)) { log.AppendFormat("missing cell r{0} c{1}; ", r, c); continue; }
                double s = scaleFor(r, c);
                if (lastFree && c == cols - 1) { s = avail / (double)Math.Max(b[2] - b[0] + 1, b[3] - b[1] + 1); }
                int bw = b[2] - b[0] + 1, bh = b[3] - b[1] + 1;
                int dw = Math.Max(1, (int)Math.Round(bw * s)), dh = Math.Max(1, (int)Math.Round(bh * s));
                int dx = (cell - dw) / 2;
                int dy = (anchor == "bottom" && !(lastFree && c == cols - 1)) ? cell - pad - dh : (cell - dh) / 2;
                Blit(px, m, w, h, b[0], b[1], bw, bh, dst, aw, dx, dy, dw, dh, c, r, cell);
                Snap(dst, aw, c * cell, r * cell, cell, cell, Palette(px, m, w, b[0], b[1], b[2], b[3], 12));
            }
        Save(dst, aw, ah, outPath);
        return "ok " + w + "x" + h + " cells=" + boxes.Count + " " + log;
    }

    // UI element: crop to opaque bbox, stretch to exact w x h, snap to flat palette (for 9-slice frames)
    public static string Fit(string inPath, string outPath, int ow, int oh)
    {
        int w, h; var px = Load(inPath, out w, out h);
        var m = Mask(px, w, h);
        int mnx = w, mny = h, mxx = 0, mxy = 0;
        for (int y = 0; y < h; y++) for (int x = 0; x < w; x++)
            if (m[y * w + x] >= 0.5f) { if (x < mnx) mnx = x; if (x > mxx) mxx = x; if (y < mny) mny = y; if (y > mxy) mxy = y; }
        if (mxx < mnx) return "empty";
        // fill enclosed transparent holes (interior eaten by background removal) with the dominant opaque color
        {
            var outside = new bool[w * h]; var st = new Stack<int>();
            for (int x = mnx; x <= mxx; x++) { st.Push(mny * w + x); st.Push(mxy * w + x); }
            for (int y = mny; y <= mxy; y++) { st.Push(y * w + mnx); st.Push(y * w + mxx); }
            while (st.Count > 0)
            {
                int p = st.Pop(); int x = p % w, y = p / w;
                if (x < mnx || x > mxx || y < mny || y > mxy || outside[p] || m[p] >= 0.5f) continue;
                outside[p] = true; st.Push(p - 1); st.Push(p + 1); st.Push(p - w); st.Push(p + w);
            }
            var pal = Palette(px, m, w, mnx, mny, mxx, mxy, 1);
            int fill = pal.Count > 0 ? pal[0] : 0; int filled = 0;
            for (int y = mny; y <= mxy; y++) for (int x = mnx; x <= mxx; x++)
            {
                int p = y * w + x;
                if (m[p] < 0.95f && !outside[p]) { px[p] = (255 << 24) | fill; m[p] = 1; filled++; }
            }
        }
        var dst = new int[ow * oh];
        Blit(px, m, w, h, mnx, mny, mxx - mnx + 1, mxy - mny + 1, dst, ow, 0, 0, ow, oh, 0, 0, Math.Max(ow, oh));
        Snap(dst, ow, 0, 0, ow, oh, Palette(px, m, w, mnx, mny, mxx, mxy, 8));
        Save(dst, ow, oh, outPath);
        return "ok bbox " + (mxx - mnx + 1) + "x" + (mxy - mny + 1);
    }

    // whole-image resize (textures)
    public static string Texture(string inPath, string outPath, int size)
    {
        int w, h; var px = Load(inPath, out w, out h);
        var m = new float[w * h]; for (int i = 0; i < m.Length; i++) m[i] = 1;
        var dst = new int[size * size];
        Blit(px, m, w, h, 0, 0, w, h, dst, size, 0, 0, size, size, 0, 0, size);
        Snap(dst, size, 0, 0, size, size, Palette(px, m, w, 0, 0, w - 1, h - 1, 6));
        Save(dst, size, size, outPath);
        return "ok";
    }

    // nearest-neighbour upscale for previewing
    public static void Preview(string inPath, string outPath, int scale)
    {
        int w, h; var px = Load(inPath, out w, out h);
        var dst = new int[w * scale * h * scale];
        for (int y = 0; y < h * scale; y++)
            for (int x = 0; x < w * scale; x++)
            {
                int c = px[(y / scale) * w + x / scale];
                if (((c >> 24) & 255) == 0) c = ((x / 8 + y / 8) % 2 == 0) ? unchecked((int)0xFF202838) : unchecked((int)0xFF283040);
                dst[y * w * scale + x] = c;
            }
        Save(dst, w * scale, h * scale, outPath);
    }
}
