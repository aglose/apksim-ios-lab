// Runs in the page's process (WPE's web process extension): the messages of a page with the frame that sent them, scripts in any frame and world,
// what can be read on the page, and which frame a navigation belongs to. The helper checks everything that comes from here: a page that has taken
// over this process can say anything.
#include <wpe/webkit-web-process-extension.h>
#include "values.h"
#include "frames.js.h"

typedef struct { WebKitFrame *frame; guint64 page; JSCValue *own; } Frame;      // `own`: what frames.js gave
static GHashTable *frames;                  // id -> Frame
static GHashTable *worlds;                  // name -> WebKitScriptWorld; "" is the page's
static GHashTable *handlers;                // page id -> GVariant a(ss)
static WebKitScriptWorld *own_world;
static WebKitWebProcessExtension *extension;

static GVariant *bytes_of(ApxWebOut *o)
{
    GVariant *v = g_variant_new_fixed_array(G_VARIANT_TYPE_BYTE, o->p, o->n, 1);
    free(o->p);
    return v;
}

// --- messages from a page ---
typedef struct { WebKitWebPage *page; guint64 frame; char *handler, *world; } Post;
static void free_post(gpointer p, GClosure *c) { Post *m = p; (void)c; g_free(m->handler); g_free(m->world); g_free(m); }
static void posted(JSCValue *value, gpointer data)
{
    Post *m = data;
    Frame *f = g_hash_table_lookup(frames, &m->frame);
    ApxWebOut o = { 0 };
    if (!f) return;
    if (!put_value(&o, value, 0)) {
        free(o.p);
        jsc_context_throw_with_name(jsc_context_get_current(), "DataCloneError", "The object can not be cloned.");
        return;
    }
    g_autoptr(JSCValue) origin = f->own ? jsc_value_object_invoke_methodv(f->own, "origin", 0, NULL) : NULL;
    g_autofree char *from = origin && jsc_value_is_string(origin) ? jsc_value_to_string(origin) : g_strdup("null");
    const char *uri = webkit_frame_get_uri(f->frame);
    webkit_web_page_send_message_to_view(m->page, webkit_user_message_new("message", g_variant_new("(sstbss@ay)", m->handler, m->world, m->frame,
        webkit_frame_is_main_frame(f->frame), uri ? uri : "", from, bytes_of(&o))), NULL, NULL, NULL);
}
static void put_handlers(const char *world, WebKitWebPage *page, WebKitFrame *frame)
{
    guint64 id = webkit_web_page_get_id(page);
    GVariant *list = g_hash_table_lookup(handlers, &id);
    WebKitScriptWorld *w = g_hash_table_lookup(worlds, world);
    if (!list || !w) return;
    g_autoptr(JSCContext) c = webkit_frame_get_js_context_for_script_world(frame, w);
    g_autoptr(JSCValue) all = NULL;
    const char *name, *in;
    GVariantIter i;
    g_variant_iter_init(&i, list);
    while (g_variant_iter_next(&i, "(&s&s)", &name, &in)) {
        if (strcmp(in, world)) continue;
        if (!all) all = jsc_value_new_object(c, NULL, NULL);
        Post *m = g_new0(Post, 1);
        *m = (Post){ page, webkit_frame_get_id(frame), g_strdup(name), g_strdup(world) };
        g_autoptr(JSCValue) post = jsc_value_new_function(c, "postMessage", G_CALLBACK(posted), m, (GDestroyNotify)(void *)free_post, G_TYPE_NONE, 1, JSC_TYPE_VALUE);
        g_autoptr(JSCValue) one = jsc_value_new_object(c, NULL, NULL);
        jsc_value_object_set_property(one, "postMessage", post);
        jsc_value_object_set_property(all, name, one);
    }
    g_autoptr(JSCValue) global = jsc_context_get_global_object(c);
    g_autoptr(JSCValue) webkit = jsc_value_object_get_property(global, "webkit");
    if (!jsc_value_is_object(webkit)) {
        if (!all) return;
        g_clear_object(&webkit);
        webkit = jsc_value_new_object(c, NULL, NULL);
        jsc_value_object_define_property_data(global, "webkit", JSC_VALUE_PROPERTY_CONFIGURABLE, webkit);
    }
    if (!all) all = jsc_value_new_object(c, NULL, NULL);
    jsc_value_object_define_property_data(webkit, "messageHandlers", JSC_VALUE_PROPERTY_CONFIGURABLE | JSC_VALUE_PROPERTY_ENUMERABLE, all);
    threw(c);
}

// --- frames ---
static char *told_path(Frame *f, const char *function, const char *address)
{
    if (!f->own) return NULL;
    g_autoptr(JSCValue) r = address ? jsc_value_object_invoke_method(f->own, function, G_TYPE_STRING, address, G_TYPE_NONE) : jsc_value_object_invoke_methodv(f->own, function, 0, NULL);
    if (threw(jsc_value_get_context(f->own)) || !r || !jsc_value_is_string(r)) return NULL;
    return jsc_value_to_string(r);
}
// The frame of a path ("0,2") in the page, 0 if there is none; its address too.
static guint64 frame_of(guint64 page, const char *path, const char **address)
{
    GHashTableIter i;
    gpointer v;
    *address = "";
    g_hash_table_iter_init(&i, frames);
    while (g_hash_table_iter_next(&i, NULL, &v)) {
        Frame *f = v;
        if (f->page != page) continue;
        g_autofree char *p = *path ? told_path(f, "path", NULL) : NULL;
        if (*path ? p && !strcmp(p, path) : webkit_frame_is_main_frame(f->frame)) {
            const char *u = webkit_frame_get_uri(f->frame);
            *address = u ? u : "";
            return webkit_frame_get_id(f->frame);
        }
    }
    return 0;
}
// (kind, address, source, its address, target, is that the main frame, its address, "" or "new" or "?")
static GVariant *told(guint64 page, const char *kind, const char *address, const char *from, const char *to)
{
    const char *from_address, *to_address = "", *how = !strcmp(to, "new") ? "new" : strchr(to, '?') ? "?" : "";
    guint64 source = frame_of(page, from, &from_address), target = *how ? 0 : frame_of(page, to, &to_address);
    return g_variant_new("(sststbss)", kind, address, source, from_address, target, target && !*to, to_address, how);
}
static void tell(const char *kind, const char *address, const char *from, const char *to, gpointer data)
{
    WebKitWebPage *page = data;
    webkit_web_page_send_message_to_view(page, webkit_user_message_new("told", told(webkit_web_page_get_id(page), kind, address, from, to)), NULL, NULL, NULL);
}
static void frame_gone(gpointer id, GObject *was) { (void)was; g_hash_table_remove(frames, id); g_free(id); }
static void free_frame(gpointer p) { Frame *f = p; g_clear_object(&f->own); g_free(f); }

static void cleared(WebKitScriptWorld *world, WebKitWebPage *page, WebKitFrame *frame, gpointer name)
{
    if (world != own_world) { put_handlers(name, page, frame); return; }
    guint64 id = webkit_frame_get_id(frame);
    Frame *f = g_hash_table_lookup(frames, &id);
    if (!f) {
        f = g_new0(Frame, 1);
        *f = (Frame){ frame, webkit_web_page_get_id(page), NULL };
        g_hash_table_insert(frames, g_memdup2(&id, sizeof id), f);
        g_object_weak_ref(G_OBJECT(frame), frame_gone, g_memdup2(&id, sizeof id));
    }
    g_autoptr(JSCContext) c = webkit_frame_get_js_context_for_script_world(frame, world);
    g_autoptr(JSCValue) t = jsc_value_new_function(c, "tell", G_CALLBACK(tell), page, NULL, G_TYPE_NONE, 4, G_TYPE_STRING, G_TYPE_STRING, G_TYPE_STRING, G_TYPE_STRING);
    jsc_context_set_value(c, "tell", t);
    JSCValue *own = jsc_context_evaluate_with_source_uri(c, FRAMES_JS, -1, "apksim:frames.js", 1);
    JSCException *e = jsc_context_get_exception(c);
    if (e) { g_autofree char *s = jsc_exception_report(e); g_printerr("apksim-web: %s\n", s); jsc_context_clear_exception(c); g_clear_object(&own); }
    g_clear_object(&f->own);
    f->own = own;
}
static WebKitScriptWorld *world_of(const char *name)
{
    WebKitScriptWorld *w = g_hash_table_lookup(worlds, name);
    if (!w) {
        w = *name ? webkit_script_world_new_with_name(name) : g_object_ref(webkit_script_world_get_default());
        char *key = g_strdup(name);
        g_hash_table_insert(worlds, key, w);
        g_signal_connect(w, "window-object-cleared", G_CALLBACK(cleared), key);
    }
    return w;
}
static void set_handlers(guint64 page, GVariant *list)
{
    GVariantIter i;
    const char *name, *world;
    g_variant_iter_init(&i, list);
    while (g_variant_iter_next(&i, "(&s&s)", &name, &world)) world_of(world);
    g_hash_table_replace(handlers, g_memdup2(&page, sizeof page), g_variant_ref(list));
}

// --- answers ---
static void answer(WebKitUserMessage *m, unsigned kind, ApxWebOut *o, const char *text, guint line, guint column, const char *address)
{
    if (kind) { free(o->p); *o = (ApxWebOut){ 0 }; apxweb_put_u8(o, APXWEB_UNDEFINED); }
    webkit_user_message_send_reply(m, webkit_user_message_new("result", g_variant_new("(u@aysuus)", kind, bytes_of(o), text ? text : "", line, column, address ? address : "")));
}
static void answer_value(WebKitUserMessage *m, JSCValue *v)
{
    ApxWebOut o = { 0 };
    bool ok = put_value(&o, v, 0);
    answer(m, ok ? APXWEB_RESULT_VALUE : APXWEB_RESULT_UNSUPPORTED, &o, ok ? "" : "JavaScript execution returned a result of an unsupported type", 0, 0, "");
}
static bool answer_exception(WebKitUserMessage *m, JSCContext *c, guint before)
{
    JSCException *e = jsc_context_get_exception(c);
    if (!e) return false;
    ApxWebOut o = { 0 };
    g_autofree char *text = jsc_exception_to_string(e);
    guint line = jsc_exception_get_line_number(e), column = jsc_exception_get_column_number(e);
    if (line == 1 && column > before) column -= before;
    answer(m, APXWEB_RESULT_EXCEPTION, &o, text, line, column, jsc_exception_get_source_uri(e));
    jsc_context_clear_exception(c);
    return true;
}
typedef struct { WebKitUserMessage *message; int uses; bool done; } Promise;
static void resolved(JSCValue *v, gpointer data) { Promise *p = data; if (!p->done) { p->done = true; answer_value(p->message, v); } }
static void rejected(JSCValue *v, gpointer data)
{
    Promise *p = data;
    if (p->done) return;
    p->done = true;
    ApxWebOut o = { 0 };
    JSCContext *c = jsc_value_get_context(v);
    g_autofree char *text = jsc_value_to_string(v);
    threw(c);
    guint at[2] = { 0, 0 };
    if (jsc_value_is_object(v)) {
        const char *const names[] = { "line", "column" };
        for (int i = 0; i < 2; i++) { g_autoptr(JSCValue) n = jsc_value_object_get_property(v, names[i]); if (!threw(c) && jsc_value_is_number(n)) at[i] = (guint)jsc_value_to_int32(n); }
    }
    answer(p->message, APXWEB_RESULT_EXCEPTION, &o, text ? text : "", at[0], at[1], "");
}
static void drop_promise(gpointer data)
{
    Promise *p = data;
    if (--p->uses) return;
    if (!p->done) { ApxWebOut o = { 0 }; answer(p->message, APXWEB_RESULT_GONE, &o, "Completion handler for function call is no longer reachable", 0, 0, ""); }
    g_object_unref(p->message);
    g_free(p);
}
static void answer_later(WebKitUserMessage *m, JSCValue *promise)
{
    JSCContext *c = jsc_value_get_context(promise);
    Promise *p = g_new0(Promise, 1);
    *p = (Promise){ g_object_ref(m), 2, false };
    g_autoptr(JSCValue) yes = jsc_value_new_function(c, NULL, G_CALLBACK(resolved), p, drop_promise, G_TYPE_NONE, 1, JSC_TYPE_VALUE);
    g_autoptr(JSCValue) no = jsc_value_new_function(c, NULL, G_CALLBACK(rejected), p, drop_promise, G_TYPE_NONE, 1, JSC_TYPE_VALUE);
    JSCValue *both[] = { yes, no };
    g_autoptr(JSCValue) r = jsc_value_object_invoke_methodv(promise, "then", 2, both);
    threw(c);
}

static Frame *main_of(guint64 page) { const char *address; guint64 id = frame_of(page, "", &address); return id ? g_hash_table_lookup(frames, &id) : NULL; }
static void eval(WebKitWebPage *page, WebKitUserMessage *m)
{
    guint64 id;
    const char *world, *source, *address;
    g_autoptr(GVariant) args = NULL;
    ApxWebOut none = { 0 };
    g_variant_get(webkit_user_message_get_parameters(m), "(&st&s&s@ay)", &world, &id, &source, &address, &args);
    Frame *f = id ? g_hash_table_lookup(frames, &id) : main_of(webkit_web_page_get_id(page));
    WebKitFrame *frame = f && f->page == webkit_web_page_get_id(page) ? f->frame : NULL;
    if (!frame) { answer(m, APXWEB_RESULT_GONE, &none, "The frame is no longer there", 0, 0, ""); return; }
    g_autoptr(JSCContext) c = webkit_frame_get_js_context_for_script_world(frame, world_of(world));
    gsize n;
    const uint8_t *p = g_variant_get_fixed_array(args, &n, 1);
    ApxWebIn in = { p, p + n, !apxweb_is_value(p, n) };
    address = *address ? address : NULL;
    if (in.bad || *p == APXWEB_UNDEFINED) {
        g_autoptr(JSCValue) v = jsc_context_evaluate_with_source_uri(c, source, -1, address, 1);
        if (!answer_exception(m, c, 0)) answer_value(m, v);
        return;
    }
    // An async function whose parameters are the arguments' names
    g_autoptr(GString) code = g_string_new("(async function(");
    g_autoptr(GPtrArray) values = g_ptr_array_new_with_free_func(g_object_unref);
    if (apxweb_u8(&in) != APXWEB_DICTIONARY) in.bad = true;
    for (uint32_t left = apxweb_u32(&in); left && !in.bad; left--) {
        ApxWebText t = apxweb_text(&in);
        g_autofree char *name = g_strndup(t.p, t.n);
        if (!g_regex_match_simple("^[\\p{L}_$][\\p{L}\\p{N}_$]*$", name, 0, 0)) { answer(m, APXWEB_RESULT_EXCEPTION, &none, "SyntaxError: an argument's name is not an identifier", 0, 0, ""); return; }
        g_string_append_printf(code, "%s%s", values->len ? "," : "", name);
        g_ptr_array_add(values, get_value(c, &in));
    }
    g_string_append(code, "){");
    guint before = (guint)code->len;
    g_string_append(code, source);
    g_string_append(code, "\n})");
    g_autoptr(JSCValue) function = jsc_context_evaluate_with_source_uri(c, code->str, (gssize)code->len, address, 1);
    if (answer_exception(m, c, before)) return;
    g_autoptr(JSCValue) promise = jsc_value_function_callv(function, values->len, (JSCValue **)values->pdata);
    if (!answer_exception(m, c, before)) answer_later(m, promise);
}

static Frame *child_of(guint64 page, Frame *f, int index)
{
    g_autofree char *path = told_path(f, "path", NULL), *child = path ? g_strdup_printf("%s%s%d", path, *path ? "," : "", index) : NULL;
    const char *address;
    guint64 id = child ? frame_of(page, child, &address) : 0;
    return id ? g_hash_table_lookup(frames, &id) : NULL;
}
static double item(JSCValue *array, guint i) { g_autoptr(JSCValue) v = jsc_value_object_get_property_at_index(array, i); return jsc_value_to_double(v); }
static guint length_of(JSCValue *array) { g_autoptr(JSCValue) n = jsc_value_object_get_property(array, "length"); return (guint)jsc_value_to_int32(n); }

static void add_nodes(guint64 page, Frame *f, double x, double y, ApxWebOut *o, uint32_t *count, int depth)
{
    if (!f || !f->own || depth > 16) return;
    g_autoptr(JSCValue) r = jsc_value_object_invoke_method(f->own, "nodes", G_TYPE_DOUBLE, x, G_TYPE_DOUBLE, y, G_TYPE_NONE);
    JSCException *e = jsc_context_get_exception(jsc_value_get_context(f->own));
    if (e) { g_autofree char *s = jsc_exception_report(e); g_printerr("apksim-web: %s\n", s); threw(jsc_value_get_context(f->own)); return; }
    g_autoptr(JSCValue) rows = jsc_value_object_get_property_at_index(r, 0);
    g_autoptr(JSCValue) kids = jsc_value_object_get_property_at_index(r, 1);
    guint n = length_of(rows);
    for (guint i = 0; i < n && o->n < APXWEB_LIMIT / 2; i++) {
        g_autoptr(JSCValue) row = jsc_value_object_get_property_at_index(rows, i);
        g_autoptr(JSCValue) id = jsc_value_new_number(jsc_value_get_context(row), (double)webkit_frame_get_id(f->frame));
        jsc_value_object_set_property_at_index(row, 8, id);
        size_t was = o->n;
        if (put_value(o, row, 1)) ++*count; else o->n = was;
    }
    n = length_of(kids);
    for (guint i = 0; i < n; i++) {
        g_autoptr(JSCValue) k = jsc_value_object_get_property_at_index(kids, i);
        add_nodes(page, child_of(page, f, (int)item(k, 0)), item(k, 1), item(k, 2), o, count, depth + 1);
    }
}
static void scroll_in(guint64 page, Frame *f, double x, double y, double left[4], int depth)
{
    if (!f || !f->own || depth > 16) return;
    g_autoptr(JSCValue) k = jsc_value_object_invoke_method(f->own, "kidAt", G_TYPE_DOUBLE, x, G_TYPE_DOUBLE, y, G_TYPE_NONE);
    if (!threw(jsc_value_get_context(f->own)) && k && jsc_value_is_array(k)) scroll_in(page, child_of(page, f, (int)item(k, 0)), item(k, 1), item(k, 2), left, depth + 1);
    g_autoptr(JSCValue) r = jsc_value_object_invoke_method(f->own, "scroll", G_TYPE_DOUBLE, x, G_TYPE_DOUBLE, y, G_TYPE_DOUBLE, left[0], G_TYPE_DOUBLE, left[1], G_TYPE_NONE);
    if (!threw(jsc_value_get_context(f->own)) && r && jsc_value_is_array(r)) for (guint i = 0; i < 4; i++) left[i] = item(r, i);
}

static gboolean asked(WebKitWebPage *page, WebKitUserMessage *m, gpointer data)
{
    (void)data;
    const char *name = webkit_user_message_get_name(m);
    GVariant *p = webkit_user_message_get_parameters(m);
    guint64 id = webkit_web_page_get_id(page);
    if (!strcmp(name, "eval")) eval(page, m);
    else if (!strcmp(name, "handlers")) {
        set_handlers(id, p);
        GHashTableIter i, j;
        gpointer v, world;
        g_hash_table_iter_init(&i, frames);
        while (g_hash_table_iter_next(&i, NULL, &v))
            if (((Frame *)v)->page == id) { g_hash_table_iter_init(&j, worlds); while (g_hash_table_iter_next(&j, &world, NULL)) put_handlers(world, page, ((Frame *)v)->frame); }
    } else if (!strcmp(name, "find")) {
        const char *address = g_variant_get_string(p, NULL);
        GHashTableIter i;
        gpointer v;
        g_autofree char *to = NULL, *from = NULL;
        guint count = 0;
        g_hash_table_iter_init(&i, frames);
        while (g_hash_table_iter_next(&i, NULL, &v)) {
            Frame *f = v;
            if (f->page != id) continue;
            count++;
            if (!to && (to = told_path(f, "find", address))) from = told_path(f, "path", NULL);
        }
        if (!to && count <= 1) { to = g_strdup(""); from = g_strdup(""); }      // there is only the main frame
        webkit_user_message_send_reply(m, webkit_user_message_new("found", told(id, "found", address, from ? from : "?", to ? to : "?")));
    } else if (!strcmp(name, "nodes")) {
        ApxWebOut o = { 0 };
        uint32_t count = 0;
        apxweb_put_u8(&o, APXWEB_ARRAY); apxweb_put_u32(&o, 0);
        add_nodes(id, main_of(id), 0, 0, &o, &count, 0);
        memcpy(o.p + 1, &count, 4);
        answer(m, APXWEB_RESULT_VALUE, &o, "", 0, 0, "");
    } else if (!strcmp(name, "scroll")) {
        double x, y, left[4] = { 0 };
        g_variant_get(p, "(dddd)", &x, &y, &left[0], &left[1]);
        scroll_in(id, main_of(id), x, y, left, 0);
        ApxWebOut o = { 0 };
        apxweb_put_u8(&o, APXWEB_ARRAY); apxweb_put_u32(&o, 4);
        for (int i = 0; i < 4; i++) { apxweb_put_u8(&o, APXWEB_NUMBER); apxweb_put_f64(&o, left[i]); }
        answer(m, APXWEB_RESULT_VALUE, &o, "", 0, 0, "");
    } else if (!strcmp(name, "fence")) {
        Frame *f = main_of(id);
        ApxWebOut o = { 0 };
        g_autoptr(JSCValue) r = f && f->own ? jsc_value_object_invoke_methodv(f->own, "fence", 0, NULL) : NULL;
        if (r && !threw(jsc_value_get_context(r)) && jsc_value_is_object(r)) answer_later(m, r);
        else answer(m, APXWEB_RESULT_GONE, &o, "", 0, 0, "");
    } else return FALSE;
    return TRUE;
}
static void page_created(WebKitWebProcessExtension *e, WebKitWebPage *page, gpointer data) { (void)e; (void)data; g_signal_connect(page, "user-message-received", G_CALLBACK(asked), NULL); }

// `data`: a(ta(ss)), the handlers of every page, as a page may get a new process at any navigation
G_MODULE_EXPORT void webkit_web_process_extension_initialize_with_user_data(WebKitWebProcessExtension *e, const GVariant *data)
{
    extension = e;
    frames = g_hash_table_new_full(g_int64_hash, g_int64_equal, g_free, free_frame);
    worlds = g_hash_table_new(g_str_hash, g_str_equal);
    handlers = g_hash_table_new_full(g_int64_hash, g_int64_equal, g_free, (GDestroyNotify)g_variant_unref);
    own_world = webkit_script_world_new_with_name("apksim");
    g_signal_connect(own_world, "window-object-cleared", G_CALLBACK(cleared), NULL);
    world_of("");
    GVariantIter i;
    guint64 page;
    GVariant *list;
    if (data && g_variant_is_of_type((GVariant *)data, G_VARIANT_TYPE("a(ta(ss))"))) {
        g_variant_iter_init(&i, (GVariant *)data);
        while (g_variant_iter_next(&i, "(t@a(ss))", &page, &list)) { set_handlers(page, list); g_variant_unref(list); }
    }
    g_signal_connect(e, "page-created", G_CALLBACK(page_created), NULL);
}
