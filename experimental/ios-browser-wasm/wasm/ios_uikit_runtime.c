// ios_uikit_runtime.c
// Minimal, zero-dependency CoreGraphics / UIKit-style framebuffer runtime compiled to WebAssembly (wasm32).
// Renders live interactive iOS screens directly into linear RGBA32 memory for HTML5 Canvas or headless PNG capture.

#include <stdint.h>

#define MAX_W 844
#define MAX_H 844
#define MAX_FB_BYTES (MAX_W * MAX_H * 4)

// Exported linear memory regions
static uint8_t framebuffer[MAX_FB_BYTES];
static char push_title[64];
static char push_body[96];

// Simulation state
static int32_t g_width = 390;
static int32_t g_height = 844;
static int32_t g_tab = 0;           // 0=Home, 1=Maps, 2=Health, 3=Push/Bio
static int32_t g_dark = 1;          // 1=dark, 0=light
static int32_t g_landscape = 0;     // 0=portrait, 1=landscape
static int32_t g_counter = 0;
static int32_t g_sensor_steps = 4280;
static int32_t g_health_steps = 6150;
static int32_t g_bluetooth = 1;     // 1=on, 0=off
static int32_t g_bio_mode = 1;      // 1=match, 0=nomatch
static int32_t g_bio_status = 0;    // 0=idle, 1=unlocked, -1=failed
static int32_t g_lat_e4 = 377749;   // 37.7749 deg * 10000
static int32_t g_lng_e4 = -1224194; // -122.4194 deg * 10000
static int32_t g_push_active = 0;
static int32_t g_push_frames = 0;
static int32_t g_frame_count = 0;
static int32_t g_ripple_x = -1;
static int32_t g_ripple_y = -1;
static int32_t g_ripple_age = 99;

// 5x7 uppercase/ASCII bitmap font for characters 32..126
// Each glyph has 5 columns, 7 rows (bit 0 = top row, bit 6 = bottom row)
static const uint8_t FONT5X7[95][5] = {
    {0x00,0x00,0x00,0x00,0x00}, // ' ' 32
    {0x00,0x00,0x5F,0x00,0x00}, // '!'
    {0x00,0x07,0x00,0x07,0x00}, // '"'
    {0x14,0x7F,0x14,0x7F,0x14}, // '#'
    {0x24,0x2A,0x7F,0x2A,0x12}, // '$'
    {0x23,0x13,0x08,0x64,0x62}, // '%'
    {0x36,0x49,0x55,0x22,0x50}, // '&'
    {0x00,0x05,0x03,0x00,0x00}, // '''
    {0x00,0x1C,0x22,0x41,0x00}, // '('
    {0x00,0x41,0x22,0x1C,0x00}, // ')'
    {0x14,0x08,0x3E,0x08,0x14}, // '*'
    {0x08,0x08,0x3E,0x08,0x08}, // '+'
    {0x00,0x50,0x30,0x00,0x00}, // ','
    {0x08,0x08,0x08,0x08,0x08}, // '-'
    {0x00,0x60,0x60,0x00,0x00}, // '.'
    {0x20,0x10,0x08,0x04,0x02}, // '/'
    {0x3E,0x51,0x49,0x45,0x3E}, // '0'
    {0x00,0x42,0x7F,0x40,0x00}, // '1'
    {0x42,0x61,0x51,0x49,0x46}, // '2'
    {0x21,0x41,0x45,0x4B,0x31}, // '3'
    {0x18,0x14,0x12,0x7F,0x10}, // '4'
    {0x27,0x45,0x45,0x45,0x39}, // '5'
    {0x3C,0x4A,0x49,0x49,0x30}, // '6'
    {0x01,0x71,0x09,0x05,0x03}, // '7'
    {0x36,0x49,0x49,0x49,0x36}, // '8'
    {0x06,0x49,0x49,0x29,0x1E}, // '9'
    {0x00,0x36,0x36,0x00,0x00}, // ':'
    {0x00,0x56,0x36,0x00,0x00}, // ';'
    {0x08,0x14,0x22,0x41,0x00}, // '<'
    {0x14,0x14,0x14,0x14,0x14}, // '='
    {0x00,0x41,0x22,0x14,0x08}, // '>'
    {0x02,0x01,0x51,0x09,0x06}, // '?'
    {0x32,0x49,0x79,0x41,0x3E}, // '@'
    {0x7E,0x11,0x11,0x11,0x7E}, // 'A'
    {0x7F,0x49,0x49,0x49,0x36}, // 'B'
    {0x3E,0x41,0x41,0x41,0x22}, // 'C'
    {0x7F,0x41,0x41,0x22,0x1C}, // 'D'
    {0x7F,0x49,0x49,0x49,0x41}, // 'E'
    {0x7F,0x09,0x09,0x09,0x01}, // 'F'
    {0x3E,0x41,0x49,0x49,0x7A}, // 'G'
    {0x7F,0x08,0x08,0x08,0x7F}, // 'H'
    {0x00,0x41,0x7F,0x41,0x00}, // 'I'
    {0x20,0x40,0x41,0x3F,0x01}, // 'J'
    {0x7F,0x08,0x14,0x22,0x41}, // 'K'
    {0x7F,0x40,0x40,0x40,0x40}, // 'L'
    {0x7F,0x02,0x0C,0x02,0x7F}, // 'M'
    {0x7F,0x04,0x08,0x10,0x7F}, // 'N'
    {0x3E,0x41,0x41,0x41,0x3E}, // 'O'
    {0x7F,0x09,0x09,0x09,0x06}, // 'P'
    {0x3E,0x41,0x51,0x21,0x5E}, // 'Q'
    {0x7F,0x09,0x19,0x29,0x46}, // 'R'
    {0x46,0x49,0x49,0x49,0x31}, // 'S'
    {0x01,0x01,0x7F,0x01,0x01}, // 'T'
    {0x3F,0x40,0x40,0x40,0x3F}, // 'U'
    {0x1F,0x20,0x40,0x20,0x1F}, // 'V'
    {0x3F,0x40,0x38,0x40,0x3F}, // 'W'
    {0x63,0x14,0x08,0x14,0x63}, // 'X'
    {0x07,0x08,0x70,0x08,0x07}, // 'Y'
    {0x61,0x51,0x49,0x45,0x43}, // 'Z'
    {0x00,0x7F,0x41,0x41,0x00}, // '['
    {0x02,0x04,0x08,0x10,0x20}, // '\'
    {0x00,0x41,0x41,0x7F,0x00}, // ']'
    {0x04,0x02,0x01,0x02,0x04}, // '^'
    {0x40,0x40,0x40,0x40,0x40}, // '_'
    {0x00,0x01,0x02,0x04,0x00}, // '`'
    {0x20,0x54,0x54,0x54,0x78}, // 'a'
    {0x7F,0x48,0x44,0x44,0x38}, // 'b'
    {0x38,0x44,0x44,0x44,0x20}, // 'c'
    {0x38,0x44,0x44,0x48,0x7F}, // 'd'
    {0x38,0x54,0x54,0x54,0x18}, // 'e'
    {0x08,0x7E,0x09,0x01,0x02}, // 'f'
    {0x0C,0x52,0x52,0x52,0x3E}, // 'g'
    {0x7F,0x08,0x04,0x04,0x78}, // 'h'
    {0x00,0x44,0x7D,0x40,0x00}, // 'i'
    {0x20,0x40,0x44,0x3D,0x00}, // 'j'
    {0x7F,0x10,0x28,0x44,0x00}, // 'k'
    {0x00,0x41,0x7F,0x40,0x00}, // 'l'
    {0x7C,0x04,0x18,0x04,0x78}, // 'm'
    {0x7C,0x08,0x04,0x04,0x78}, // 'n'
    {0x38,0x44,0x44,0x44,0x38}, // 'o'
    {0x7C,0x14,0x14,0x14,0x08}, // 'p'
    {0x08,0x14,0x14,0x18,0x7C}, // 'q'
    {0x7C,0x08,0x04,0x04,0x08}, // 'r'
    {0x48,0x54,0x54,0x54,0x20}, // 's'
    {0x04,0x3F,0x44,0x40,0x20}, // 't'
    {0x3C,0x40,0x40,0x20,0x7C}, // 'u'
    {0x1C,0x20,0x40,0x20,0x1C}, // 'v'
    {0x3C,0x40,0x30,0x40,0x3C}, // 'w'
    {0x44,0x28,0x10,0x28,0x44}, // 'x'
    {0x0C,0x50,0x50,0x50,0x3C}, // 'y'
    {0x44,0x64,0x54,0x4C,0x44}, // 'z'
    {0x00,0x08,0x36,0x41,0x00}, // '{'
    {0x00,0x00,0x7F,0x00,0x00}, // '|'
    {0x00,0x41,0x36,0x08,0x00}, // '}'
    {0x08,0x04,0x08,0x10,0x08}, // '~'
};

static inline uint32_t rgba(uint8_t r, uint8_t g, uint8_t b, uint8_t a) {
    return ((uint32_t)r) | ((uint32_t)g << 8) | ((uint32_t)b << 16) | ((uint32_t)a << 24);
}

static inline void blend_pixel(int32_t x, int32_t y, uint8_t r, uint8_t g, uint8_t b, uint8_t a) {
    if (x < 0 || y < 0 || x >= g_width || y >= g_height || a == 0) return;
    int32_t idx = (y * g_width + x) * 4;
    if (a == 255) {
        framebuffer[idx] = r;
        framebuffer[idx + 1] = g;
        framebuffer[idx + 2] = b;
        framebuffer[idx + 3] = 255;
    } else {
        uint32_t ia = 255 - a;
        framebuffer[idx]     = (uint8_t)((r * a + framebuffer[idx]     * ia) / 255);
        framebuffer[idx + 1] = (uint8_t)((g * a + framebuffer[idx + 1] * ia) / 255);
        framebuffer[idx + 2] = (uint8_t)((b * a + framebuffer[idx + 2] * ia) / 255);
        framebuffer[idx + 3] = 255;
    }
}

static void fill_rect(int32_t x, int32_t y, int32_t w, int32_t h, uint32_t col) {
    uint8_t r = (uint8_t)(col & 0xFF);
    uint8_t g = (uint8_t)((col >> 8) & 0xFF);
    uint8_t b = (uint8_t)((col >> 16) & 0xFF);
    uint8_t a = (uint8_t)((col >> 24) & 0xFF);
    int32_t x0 = x < 0 ? 0 : x;
    int32_t y0 = y < 0 ? 0 : y;
    int32_t x1 = x + w > g_width ? g_width : x + w;
    int32_t y1 = y + h > g_height ? g_height : y + h;
    for (int32_t py = y0; py < y1; py++) {
        for (int32_t px = x0; px < x1; px++) {
            blend_pixel(px, py, r, g, b, a);
        }
    }
}

static void fill_rounded_rect(int32_t x, int32_t y, int32_t w, int32_t h, int32_t rad, uint32_t col) {
    uint8_t r = (uint8_t)(col & 0xFF);
    uint8_t g = (uint8_t)((col >> 8) & 0xFF);
    uint8_t b = (uint8_t)((col >> 16) & 0xFF);
    uint8_t a = (uint8_t)((col >> 24) & 0xFF);
    if (rad * 2 > w) rad = w / 2;
    if (rad * 2 > h) rad = h / 2;
    int32_t r2 = rad * rad;
    for (int32_t py = y; py < y + h; py++) {
        if (py < 0 || py >= g_height) continue;
        for (int32_t px = x; px < x + w; px++) {
            if (px < 0 || px >= g_width) continue;
            int32_t dx = 0, dy = 0;
            if (px < x + rad) dx = (x + rad) - px;
            else if (px >= x + w - rad) dx = px - (x + w - rad - 1);
            if (py < y + rad) dy = (y + rad) - py;
            else if (py >= y + h - rad) dy = py - (y + h - rad - 1);
            if (dx == 0 || dy == 0 || (dx * dx + dy * dy <= r2)) {
                blend_pixel(px, py, r, g, b, a);
            }
        }
    }
}

static void fill_circle(int32_t cx, int32_t cy, int32_t rad, uint32_t col) {
    uint8_t r = (uint8_t)(col & 0xFF);
    uint8_t g = (uint8_t)((col >> 8) & 0xFF);
    uint8_t b = (uint8_t)((col >> 16) & 0xFF);
    uint8_t a = (uint8_t)((col >> 24) & 0xFF);
    int32_t r2 = rad * rad;
    for (int32_t dy = -rad; dy <= rad; dy++) {
        for (int32_t dx = -rad; dx <= rad; dx++) {
            if (dx * dx + dy * dy <= r2) {
                blend_pixel(cx + dx, cy + dy, r, g, b, a);
            }
        }
    }
}

static void stroke_circle(int32_t cx, int32_t cy, int32_t rad, int32_t thick, uint32_t col) {
    uint8_t r = (uint8_t)(col & 0xFF);
    uint8_t g = (uint8_t)((col >> 8) & 0xFF);
    uint8_t b = (uint8_t)((col >> 16) & 0xFF);
    uint8_t a = (uint8_t)((col >> 24) & 0xFF);
    int32_t ro2 = rad * rad;
    int32_t ri = rad - thick;
    int32_t ri2 = ri > 0 ? ri * ri : 0;
    for (int32_t dy = -rad; dy <= rad; dy++) {
        for (int32_t dx = -rad; dx <= rad; dx++) {
            int32_t d2 = dx * dx + dy * dy;
            if (d2 <= ro2 && d2 >= ri2) {
                blend_pixel(cx + dx, cy + dy, r, g, b, a);
            }
        }
    }
}

static void draw_text(int32_t x, int32_t y, const char* s, int32_t scale, uint32_t col) {
    uint8_t r = (uint8_t)(col & 0xFF);
    uint8_t g = (uint8_t)((col >> 8) & 0xFF);
    uint8_t b = (uint8_t)((col >> 16) & 0xFF);
    uint8_t a = (uint8_t)((col >> 24) & 0xFF);
    int32_t cx = x;
    while (*s) {
        unsigned char ch = (unsigned char)(*s++);
        if (ch < 32 || ch > 126) ch = '?';
        const uint8_t* glyph = FONT5X7[ch - 32];
        for (int32_t col_i = 0; col_i < 5; col_i++) {
            uint8_t bits = glyph[col_i];
            for (int32_t row_i = 0; row_i < 7; row_i++) {
                if (bits & (1 << row_i)) {
                    for (int32_t sy = 0; sy < scale; sy++) {
                        for (int32_t sx = 0; sx < scale; sx++) {
                            blend_pixel(cx + col_i * scale + sx, y + row_i * scale + sy, r, g, b, a);
                        }
                    }
                }
            }
        }
        cx += 6 * scale;
    }
}

static int32_t str_len(const char* s) {
    int32_t n = 0;
    while (s[n]) n++;
    return n;
}

static void draw_text_centered(int32_t x, int32_t w, int32_t y, const char* s, int32_t scale, uint32_t col) {
    int32_t tw = str_len(s) * 6 * scale - scale;
    draw_text(x + (w - tw) / 2, y, s, scale, col);
}

static void format_int(char* buf, int32_t val) {
    char tmp[16];
    int32_t i = 0, neg = 0;
    uint32_t u;
    if (val < 0) {
        neg = 1;
        u = (uint32_t)(-val);
    } else {
        u = (uint32_t)val;
    }
    if (u == 0) {
        tmp[i++] = '0';
    } else {
        while (u > 0) {
            tmp[i++] = (char)('0' + (u % 10));
            u /= 10;
        }
    }
    int32_t pos = 0;
    if (neg) buf[pos++] = '-';
    while (i > 0) buf[pos++] = tmp[--i];
    buf[pos] = 0;
}

static void format_coord(char* buf, int32_t val_e4) {
    int32_t neg = val_e4 < 0;
    uint32_t u = neg ? (uint32_t)(-val_e4) : (uint32_t)val_e4;
    uint32_t whole = u / 10000;
    uint32_t frac = u % 10000;
    int32_t pos = 0;
    if (neg) buf[pos++] = '-';
    char wbuf[16];
    format_int(wbuf, (int32_t)whole);
    for (int32_t i = 0; wbuf[i]; i++) buf[pos++] = wbuf[i];
    buf[pos++] = '.';
    buf[pos++] = (char)('0' + (frac / 1000) % 10);
    buf[pos++] = (char)('0' + (frac / 100) % 10);
    buf[pos++] = (char)('0' + (frac / 10) % 10);
    buf[pos++] = (char)('0' + (frac % 10));
    buf[pos] = 0;
}

static void str_cat(char* dst, const char* src) {
    int32_t i = 0;
    while (dst[i]) i++;
    int32_t j = 0;
    while (src[j]) dst[i++] = src[j++];
    dst[i] = 0;
}

// Exported accessors
uint8_t* sim_framebuffer_ptr(void) { return framebuffer; }
char* sim_push_title_ptr(void) { return push_title; }
char* sim_push_body_ptr(void) { return push_body; }
int32_t sim_width(void) { return g_width; }
int32_t sim_height(void) { return g_height; }
int32_t sim_frame_count(void) { return g_frame_count; }
int32_t sim_get_tab(void) { return g_tab; }
int32_t sim_get_counter(void) { return g_counter; }
int32_t sim_get_dark(void) { return g_dark; }
int32_t sim_get_landscape(void) { return g_landscape; }
int32_t sim_get_sensor_steps(void) { return g_sensor_steps; }
int32_t sim_get_health_steps(void) { return g_health_steps; }
int32_t sim_get_bluetooth(void) { return g_bluetooth; }
int32_t sim_get_bio_mode(void) { return g_bio_mode; }
int32_t sim_get_bio_status(void) { return g_bio_status; }
int32_t sim_get_lat_e4(void) { return g_lat_e4; }
int32_t sim_get_lng_e4(void) { return g_lng_e4; }
int32_t sim_get_push_active(void) { return g_push_active; }

void sim_init(void) {
    g_width = 390;
    g_height = 844;
    g_tab = 0;
    g_dark = 1;
    g_landscape = 0;
    g_counter = 0;
    g_sensor_steps = 4280;
    g_health_steps = 6150;
    g_bluetooth = 1;
    g_bio_mode = 1;
    g_bio_status = 0;
    g_lat_e4 = 377749;
    g_lng_e4 = -1224194;
    g_push_active = 0;
    g_push_frames = 0;
    g_frame_count = 0;
    g_ripple_age = 99;
    push_title[0] = 0;
    push_body[0] = 0;
}

void sim_set_tab(int32_t tab) {
    if (tab >= 0 && tab <= 3) g_tab = tab;
}

void sim_set_appearance(int32_t dark) {
    g_dark = dark ? 1 : 0;
}

void sim_set_landscape(int32_t landscape) {
    g_landscape = landscape ? 1 : 0;
    g_width = g_landscape ? 844 : 390;
    g_height = g_landscape ? 390 : 844;
}

void sim_rotate(void) {
    sim_set_landscape(!g_landscape);
}

void sim_increment_counter(int32_t delta) {
    g_counter += delta;
}

void sim_reset_counter(void) {
    g_counter = 0;
}

void sim_set_location(int32_t lat_e4, int32_t lng_e4) {
    g_lat_e4 = lat_e4;
    g_lng_e4 = lng_e4;
}

void sim_set_bluetooth(int32_t on) {
    g_bluetooth = on ? 1 : 0;
}

void sim_set_biometrics(int32_t match) {
    g_bio_mode = match ? 1 : 0;
    g_bio_status = match ? 1 : -1;
}

void sim_trigger_biometrics_auth(void) {
    g_bio_status = g_bio_mode ? 1 : -1;
}

void sim_set_sensor_steps(int32_t steps) {
    if (steps < 0) steps = 0;
    g_sensor_steps = steps;
}

void sim_set_health_steps(int32_t steps) {
    if (steps < 0) steps = 0;
    g_health_steps = steps;
}

void sim_trigger_push(void) {
    g_push_active = 1;
    g_push_frames = 0;
}

void sim_dismiss_push(void) {
    g_push_active = 0;
}

void sim_record_tap(int32_t x, int32_t y) {
    g_ripple_x = x;
    g_ripple_y = y;
    g_ripple_age = 0;
}

static void draw_home_screen(uint32_t card, uint32_t card2, uint32_t fg, uint32_t muted, uint32_t accent, uint32_t green, uint32_t orange) {
    int32_t pad = 20;
    int32_t content_y = g_landscape ? 44 : 112;
    int32_t cw = g_width - pad * 2;

    if (!g_landscape) {
        // Hero Counter Card
        fill_rounded_rect(pad, content_y, cw, 220, 22, card);
        draw_text(pad + 20, content_y + 20, "UIKIT COUNTER", 2, muted);

        char cbuf[24];
        format_int(cbuf, g_counter);
        draw_text_centered(pad, cw, content_y + 62, cbuf, 6, fg);

        // +1 Increment button: [pad+20, content_y+142, 165, 52]
        fill_rounded_rect(pad + 20, content_y + 142, 165, 52, 14, accent);
        draw_text_centered(pad + 20, 165, content_y + 161, "+1 Increment", 2, rgba(255,255,255,255));

        // Reset button: [pad+198, content_y+142, 132, 52]
        fill_rounded_rect(pad + 198, content_y + 142, 132, 52, 14, card2);
        draw_text_centered(pad + 198, 132, content_y + 161, "Reset", 2, fg);

        // Status cards grid
        int32_t gy = content_y + 240;
        int32_t half = (cw - 14) / 2;

        // Appearance card
        fill_rounded_rect(pad, gy, half, 96, 18, card);
        draw_text(pad + 14, gy + 16, "APPEARANCE", 1, muted);
        draw_text(pad + 14, gy + 44, g_dark ? "Dark Mode" : "Light Mode", 2, fg);

        // Bluetooth card
        fill_rounded_rect(pad + half + 14, gy, half, 96, 18, card);
        draw_text(pad + half + 28, gy + 16, "BLUETOOTH", 1, muted);
        draw_text(pad + half + 28, gy + 44, g_bluetooth ? "Powered On" : "Powered Off", 2, g_bluetooth ? green : orange);

        // Runtime Info card
        int32_t ry = gy + 112;
        fill_rounded_rect(pad, ry, cw, 164, 18, card);
        draw_text(pad + 18, ry + 18, "WASM COREGRAPHICS RUNTIME", 2, accent);
        draw_text(pad + 18, ry + 50, "Engine: clang wasm32 -> RGBA", 1, fg);
        draw_text(pad + 18, ry + 72, "Bridge: apksim control protocol", 1, fg);

        char fbuf[48] = "Frames rendered: ";
        char nbuf[16];
        format_int(nbuf, g_frame_count);
        str_cat(fbuf, nbuf);
        draw_text(pad + 18, ry + 96, fbuf, 1, muted);

        // Quick Theme Toggle button inside Runtime card
        fill_rounded_rect(pad + 18, ry + 116, cw - 36, 36, 10, card2);
        draw_text_centered(pad + 18, cw - 36, ry + 127, "Toggle Appearance", 2, fg);
    } else {
        // Landscape layout (844 x 390)
        int32_t left_w = 390;
        fill_rounded_rect(pad, content_y, left_w, 240, 18, card);
        draw_text(pad + 18, content_y + 18, "UIKIT COUNTER", 2, muted);
        char cbuf[24];
        format_int(cbuf, g_counter);
        draw_text_centered(pad, left_w, content_y + 58, cbuf, 6, fg);
        fill_rounded_rect(pad + 20, content_y + 164, 175, 50, 12, accent);
        draw_text_centered(pad + 20, 175, content_y + 182, "+1 Increment", 2, rgba(255,255,255,255));
        fill_rounded_rect(pad + 210, content_y + 164, 160, 50, 12, card2);
        draw_text_centered(pad + 210, 160, content_y + 182, "Reset", 2, fg);

        int32_t rx = pad + left_w + 18;
        int32_t rw = g_width - rx - pad;
        fill_rounded_rect(rx, content_y, rw, 112, 18, card);
        draw_text(rx + 18, content_y + 16, "SYSTEM TELEMETRY", 2, accent);
        draw_text(rx + 18, content_y + 48, g_dark ? "Appearance: Dark" : "Appearance: Light", 2, fg);
        draw_text(rx + 18, content_y + 76, g_bluetooth ? "Bluetooth: ON" : "Bluetooth: OFF", 2, g_bluetooth ? green : orange);

        fill_rounded_rect(rx, content_y + 128, rw, 112, 18, card);
        draw_text(rx + 18, content_y + 146, "WASM32 FRAMEBUFFER", 2, muted);
        draw_text(rx + 18, content_y + 178, "844x390 Landscape", 2, fg);
    }
}

static void draw_maps_screen(uint32_t card, uint32_t card2, uint32_t fg, uint32_t muted, uint32_t accent) {
    int32_t pad = 20;
    int32_t content_y = g_landscape ? 44 : 112;
    int32_t cw = g_width - pad * 2;
    int32_t map_h = g_landscape ? 170 : 360;

    // Map background
    uint32_t map_bg = g_dark ? rgba(22, 34, 48, 255) : rgba(215, 232, 245, 255);
    uint32_t park_col = g_dark ? rgba(28, 56, 44, 255) : rgba(182, 224, 190, 255);
    uint32_t road_col = g_dark ? rgba(44, 62, 84, 255) : rgba(246, 249, 252, 255);

    fill_rounded_rect(pad, content_y, cw, map_h, 20, map_bg);

    // Park blocks
    fill_rounded_rect(pad + 26, content_y + 28, cw / 3, map_h / 3, 12, park_col);
    fill_rounded_rect(pad + cw - cw / 3 - 26, content_y + map_h - map_h / 3 - 24, cw / 3, map_h / 3, 12, park_col);

    // Grid roads
    for (int32_t gx = pad + 40; gx < pad + cw - 10; gx += 58) {
        fill_rect(gx, content_y + 8, 4, map_h - 16, road_col);
    }
    for (int32_t gy = content_y + 42; gy < content_y + map_h - 10; gy += 56) {
        fill_rect(pad + 8, gy, cw - 16, 4, road_col);
    }

    // Map coordinates to pin position inside map box
    int32_t norm_x = ((g_lng_e4 + 1800000) * (cw - 60)) / 3600000;
    int32_t norm_y = ((900000 - g_lat_e4) * (map_h - 60)) / 1800000;
    if (norm_x < 24) norm_x = 24;
    if (norm_x > cw - 24) norm_x = cw - 24;
    if (norm_y < 24) norm_y = 24;
    if (norm_y > map_h - 24) norm_y = map_h - 24;

    int32_t px = pad + norm_x;
    int32_t py = content_y + norm_y;
    int32_t pulse = 18 + ((g_frame_count / 3) % 12);
    fill_circle(px, py, pulse, rgba(10, 132, 255, 65));
    fill_circle(px, py, 10, rgba(255, 255, 255, 255));
    fill_circle(px, py, 7, accent);

    // Coordinates HUD
    int32_t hud_y = content_y + map_h + 14;
    int32_t hud_h = g_landscape ? 68 : 136;
    fill_rounded_rect(pad, hud_y, cw, hud_h, 18, card);

    char lat_s[32] = "LAT: ";
    char lng_s[32] = "LNG: ";
    char nb[20];
    format_coord(nb, g_lat_e4);
    str_cat(lat_s, nb);
    format_coord(nb, g_lng_e4);
    str_cat(lng_s, nb);

    if (!g_landscape) {
        draw_text(pad + 18, hud_y + 18, "CORELOCATION MOCK GPS", 2, muted);
        draw_text(pad + 18, hud_y + 52, lat_s, 2, fg);
        draw_text(pad + 18, hud_y + 84, lng_s, 2, fg);

        // 3 preset city buttons
        int32_t by = hud_y + hud_h + 16;
        int32_t bw = (cw - 20) / 3;
        fill_rounded_rect(pad, by, bw, 46, 12, card2);
        draw_text_centered(pad, bw, by + 16, "SF", 2, fg);

        fill_rounded_rect(pad + bw + 10, by, bw, 46, 12, card2);
        draw_text_centered(pad + bw + 10, bw, by + 16, "Tokyo", 2, fg);

        fill_rounded_rect(pad + (bw + 10) * 2, by, bw, 46, 12, card2);
        draw_text_centered(pad + (bw + 10) * 2, bw, by + 16, "London", 2, fg);
    } else {
        draw_text(pad + 18, hud_y + 16, lat_s, 2, fg);
        draw_text(pad + 260, hud_y + 16, lng_s, 2, fg);
        draw_text(pad + 18, hud_y + 44, "CoreLocation Simulated GPS", 1, muted);
    }
}

static void draw_health_screen(uint32_t card, uint32_t card2, uint32_t fg, uint32_t muted, uint32_t accent, uint32_t green, uint32_t pink) {
    int32_t pad = 20;
    int32_t content_y = g_landscape ? 44 : 112;
    int32_t cw = g_width - pad * 2;

    char sbuf[24], hbuf[24];
    format_int(sbuf, g_sensor_steps);
    format_int(hbuf, g_health_steps);

    if (!g_landscape) {
        // CoreMotion Pedometer card
        fill_rounded_rect(pad, content_y, cw, 165, 20, card);
        draw_text(pad + 18, content_y + 18, "COREMOTION PEDOMETER", 2, muted);
        draw_text(pad + 18, content_y + 52, sbuf, 4, green);
        draw_text(pad + 18, content_y + 92, "steps (goal 10000)", 1, muted);

        // Progress bar
        int32_t bar_w = cw - 36;
        int32_t fill_w = (g_sensor_steps * bar_w) / 10000;
        if (fill_w > bar_w) fill_w = bar_w;
        fill_rounded_rect(pad + 18, content_y + 114, bar_w, 16, 8, card2);
        if (fill_w > 6) fill_rounded_rect(pad + 18, content_y + 114, fill_w, 16, 8, green);

        // HealthKit Card
        int32_t hy = content_y + 185;
        fill_rounded_rect(pad, hy, cw, 220, 20, card);
        draw_text(pad + 18, hy + 18, "HEALTHKIT DAILY STEPS", 2, muted);
        draw_text(pad + 18, hy + 52, hbuf, 4, pink);

        // Mini bar chart (7 days, last bar tracks g_health_steps)
        int32_t bars[7] = {3800, 5200, 6900, 4400, 8100, 5700, g_health_steps};
        int32_t chart_x = pad + 24;
        int32_t chart_base = hy + 194;
        int32_t slot = (cw - 48) / 7;
        for (int32_t i = 0; i < 7; i++) {
            int32_t bh = (bars[i] * 78) / 10000;
            if (bh < 8) bh = 8;
            if (bh > 84) bh = 84;
            uint32_t bcol = (i == 6) ? pink : accent;
            fill_rounded_rect(chart_x + i * slot + 6, chart_base - bh, slot - 12, bh, 6, bcol);
        }

        // Action buttons
        int32_t by = hy + 240;
        int32_t bw = (cw - 14) / 2;
        fill_rounded_rect(pad, by, bw, 52, 14, green);
        draw_text_centered(pad, bw, by + 19, "+250 Steps", 2, rgba(12, 20, 14, 255));

        fill_rounded_rect(pad + bw + 14, by, bw, 52, 14, pink);
        draw_text_centered(pad + bw + 14, bw, by + 19, "Sync Health", 2, rgba(255, 255, 255, 255));
    } else {
        int32_t half = (cw - 16) / 2;
        fill_rounded_rect(pad, content_y, half, 220, 18, card);
        draw_text(pad + 18, content_y + 18, "COREMOTION STEPS", 2, muted);
        draw_text(pad + 18, content_y + 62, sbuf, 4, green);

        fill_rounded_rect(pad + half + 16, content_y, half, 220, 18, card);
        draw_text(pad + half + 34, content_y + 18, "HEALTHKIT STEPS", 2, muted);
        draw_text(pad + half + 34, content_y + 62, hbuf, 4, pink);
    }
}

static void draw_push_bio_screen(uint32_t card, uint32_t card2, uint32_t fg, uint32_t muted, uint32_t accent, uint32_t green, uint32_t red) {
    int32_t pad = 20;
    int32_t content_y = g_landscape ? 44 : 112;
    int32_t cw = g_width - pad * 2;

    if (!g_landscape) {
        // Face ID / Biometrics card
        fill_rounded_rect(pad, content_y, cw, 226, 20, card);
        draw_text(pad + 18, content_y + 18, "LOCALAUTH FACE ID", 2, muted);

        uint32_t ring_col = g_bio_status == 1 ? green : (g_bio_status == -1 ? red : accent);
        stroke_circle(pad + cw / 2, content_y + 84, 30, 4, ring_col);
        fill_circle(pad + cw / 2 - 10, content_y + 78, 3, ring_col);
        fill_circle(pad + cw / 2 + 10, content_y + 78, 3, ring_col);
        fill_rect(pad + cw / 2 - 8, content_y + 92, 16, 3, ring_col);

        const char* status_str = g_bio_status == 1 ? "Status: Authenticated" :
                                 (g_bio_status == -1 ? "Status: Failed / NoMatch" : "Status: Ready");
        draw_text_centered(pad, cw, content_y + 126, status_str, 2, ring_col);

        // Authenticate button
        fill_rounded_rect(pad + 18, content_y + 158, cw - 36, 48, 12, accent);
        draw_text_centered(pad + 18, cw - 36, content_y + 175, "Authenticate Face ID", 2, rgba(255,255,255,255));

        // CoreBluetooth Card
        int32_t bty = content_y + 244;
        fill_rounded_rect(pad, bty, cw, 114, 20, card);
        draw_text(pad + 18, bty + 16, "COREBLUETOOTH RADIO", 2, muted);
        draw_text(pad + 18, bty + 48, g_bluetooth ? "State: poweredOn" : "State: poweredOff", 2, g_bluetooth ? green : red);
        fill_rounded_rect(pad + cw - 116, bty + 36, 98, 42, 12, card2);
        draw_text_centered(pad + cw - 116, 98, bty + 50, g_bluetooth ? "Turn Off" : "Turn On", 2, fg);

        // APNs Push Card
        int32_t py = bty + 132;
        fill_rounded_rect(pad, py, cw, 122, 20, card);
        draw_text(pad + 18, py + 16, "APNS PUSH NOTIFICATIONS", 2, muted);
        draw_text(pad + 18, py + 44, g_push_active ? push_title : "No active banner", 2, fg);
        fill_rounded_rect(pad + 18, py + 72, cw - 36, 36, 10, card2);
        draw_text_centered(pad + 18, cw - 36, py + 83, "Send Test Push", 2, fg);
    } else {
        int32_t half = (cw - 16) / 2;
        fill_rounded_rect(pad, content_y, half, 220, 18, card);
        draw_text(pad + 18, content_y + 18, "LOCALAUTH FACE ID", 2, muted);
        const char* status_str = g_bio_status == 1 ? "Authenticated" :
                                 (g_bio_status == -1 ? "NoMatch" : "Ready");
        draw_text(pad + 18, content_y + 62, status_str, 3, g_bio_status == 1 ? green : (g_bio_status == -1 ? red : accent));

        fill_rounded_rect(pad + half + 16, content_y, half, 220, 18, card);
        draw_text(pad + half + 34, content_y + 18, "BLUETOOTH & APNS", 2, muted);
        draw_text(pad + half + 34, content_y + 62, g_bluetooth ? "BT: Powered On" : "BT: Powered Off", 2, fg);
    }
}

void sim_render_frame(void) {
    g_frame_count++;

    uint32_t bg     = g_dark ? rgba(14, 16, 22, 255)   : rgba(242, 244, 248, 255);
    uint32_t card   = g_dark ? rgba(26, 30, 40, 255)   : rgba(255, 255, 255, 255);
    uint32_t card2  = g_dark ? rgba(42, 48, 62, 255)   : rgba(226, 232, 242, 255);
    uint32_t fg     = g_dark ? rgba(244, 247, 252, 255): rgba(18, 22, 30, 255);
    uint32_t muted  = g_dark ? rgba(142, 152, 174, 255): rgba(96, 108, 128, 255);
    uint32_t accent = rgba(10, 132, 255, 255);
    uint32_t green  = rgba(48, 209, 88, 255);
    uint32_t orange = rgba(255, 159, 10, 255);
    uint32_t pink   = rgba(255, 55, 95, 255);
    uint32_t red    = rgba(255, 69, 58, 255);

    // Clear framebuffer
    fill_rect(0, 0, g_width, g_height, bg);

    // Status bar & Dynamic Island (portrait)
    if (!g_landscape) {
        draw_text(28, 18, "9:41", 2, fg);
        // Dynamic Island pill
        fill_rounded_rect((g_width - 118) / 2, 11, 118, 30, 15, rgba(0, 0, 0, 255));
        // Signal / Wi-Fi / Battery
        fill_rect(g_width - 78, 24, 4, 6, fg);
        fill_rect(g_width - 72, 21, 4, 9, fg);
        fill_rect(g_width - 66, 18, 4, 12, fg);
        fill_rounded_rect(g_width - 52, 18, 26, 12, 3, fg);
        fill_rounded_rect(g_width - 50, 20, 20, 8, 2, green);

        // Navigation title
        const char* titles[4] = {"Home", "Maps", "Health", "Push & Bio"};
        draw_text(22, 60, titles[g_tab], 3, fg);
        draw_text(g_width - 120, 68, "iOS WASM", 2, accent);
    } else {
        draw_text(22, 12, "9:41  iOS WASM Runtime", 2, fg);
        const char* titles[4] = {"Home", "Maps", "Health", "Push & Bio"};
        draw_text(g_width - 160, 12, titles[g_tab], 2, accent);
    }

    // Active screen
    if (g_tab == 0) draw_home_screen(card, card2, fg, muted, accent, green, orange);
    else if (g_tab == 1) draw_maps_screen(card, card2, fg, muted, accent);
    else if (g_tab == 2) draw_health_screen(card, card2, fg, muted, accent, green, pink);
    else draw_push_bio_screen(card, card2, fg, muted, accent, green, red);

    // Bottom UITabBar
    int32_t tab_h = g_landscape ? 58 : 86;
    int32_t tab_y = g_height - tab_h;
    fill_rect(0, tab_y, g_width, tab_h, card);
    fill_rect(0, tab_y, g_width, 1, card2);

    const char* tab_labels[4] = {"Home", "Maps", "Health", "Push"};
    int32_t tw = g_width / 4;
    for (int32_t i = 0; i < 4; i++) {
        int32_t tx = i * tw;
        uint32_t col = (i == g_tab) ? accent : muted;
        fill_rounded_rect(tx + tw / 2 - 14, tab_y + 12, 28, 18, 6, col);
        draw_text_centered(tx, tw, tab_y + 38, tab_labels[i], 2, col);
    }

    // Home indicator pill
    if (!g_landscape) {
        fill_rounded_rect((g_width - 134) / 2, g_height - 14, 134, 5, 2, muted);
    }

    // Active APNs Push Notification Banner Overlay
    if (g_push_active) {
        int32_t bw = g_width - 28;
        int32_t bx = 14;
        int32_t by = g_landscape ? 10 : 48;
        uint32_t banner_bg = g_dark ? rgba(36, 42, 56, 245) : rgba(255, 255, 255, 245);
        fill_rounded_rect(bx, by, bw, 74, 18, banner_bg);
        fill_rounded_rect(bx + 14, by + 16, 42, 42, 10, accent);
        draw_text(bx + 24, by + 30, "AP", 2, rgba(255,255,255,255));
        draw_text(bx + 68, by + 16, push_title[0] ? push_title : "Notification", 2, fg);
        draw_text(bx + 68, by + 42, push_body[0] ? push_body : "Simulated APNs payload", 1, muted);
        g_push_frames++;
    }

    // Touch ripple indicator
    if (g_ripple_age < 12 && g_ripple_x >= 0) {
        int32_t r = 10 + g_ripple_age * 2;
        uint8_t a = (uint8_t)(200 - g_ripple_age * 16);
        stroke_circle(g_ripple_x, g_ripple_y, r, 3, rgba(10, 132, 255, a));
        g_ripple_age++;
    }
}
