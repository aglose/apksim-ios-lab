#ifndef APXWEB_HELPER_H
#define APXWEB_HELPER_H
#include <wpe/webkit.h>
#include "protocol.h"

void send_out(ApxWebOut *o);                    // takes it
void say_gap(uint32_t view, const char *format, ...) G_GNUC_PRINTF(2, 3);
_Noreturn void broken(const char *format, ...) G_GNUC_PRINTF(1, 2);     // the runner's messages make no sense: tell it, end
char *text_of(ApxWebIn *in);                    // to be freed
uint64_t next_id(void);
uint32_t view_of(WebKitWebView *v);

// requests.c: every request of the engine is a question to the runner. Pages by http and https come through a proxy that only this process has.
void requests_start(WebKitWebContext *context, WebKitNetworkSession *session, char **schemes);
bool requests_message(ApxWebMessage *m);        // RESPOND, DATA, END, FAIL: false if it is another op
bool request_error(const char *address, int *code, char **text);       // what FAIL said about it, once
char *request_replace(const char *method, ApxWebText body);            // a header's value that makes the next load use that method and body
void requests_forget(WebKitWebView *v);
#define LOAD_HEADER "X-Apksim-Load"
#endif
