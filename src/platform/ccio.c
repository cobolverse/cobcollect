// SPDX-License-Identifier: MIT
// HTTP reactor. No callback runs COBOL or blocks on a downstream transfer.
#define _GNU_SOURCE
#include "queue.h"
#include <curl/curl.h>
#include <microhttpd.h>
#include <openssl/crypto.h>
#include <arpa/inet.h>
#include <stdio.h>
#include <unistd.h>
#include <stdlib.h>
#include <signal.h>
#include <time.h>
#include <string.h>
#include <strings.h>

typedef struct {
    char *body;
    unsigned len;
    int authn, framing, chunked, media, encoded, error;
    uint64_t start;
} Request;

static struct MHD_Daemon *daemon_http;
static struct MHD_Connection *pending;
static volatile sig_atomic_t shutdown_flag;
static uint64_t window;
static int requests;
static Record *record;
static CURLM *multi;
static CURL *transfer;
static struct curl_slist *headers;
static long http;
static char payload[LIMIT], response[65536];
static size_t used;
static bool invalid;
static uint64_t retry_after;

static void stop(int sig) { (void)sig; shutdown_flag=1; }

static bool json_media(const char *mime) {
    if (!mime || strncasecmp(mime,"application/json",16)) return false;
    mime += 16;
    if (!*mime) return true;
    if (*mime++ != ';') return false;
    while (*mime==' ' || *mime=='\t') mime++;
    return !strcasecmp(mime,"charset=utf-8") || !strcasecmp(mime,"charset=\"utf-8\"");
}

static enum MHD_Result inspect(void *ctx, enum MHD_ValueKind kind,
                               const char *key, const char *value) {
    Request *r = ctx;
    (void)kind;
    if (!strcasecmp(key,"Authorization")) {
        r->authn++;
        if (strlen(value)!=71 || CRYPTO_memcmp(value,auth,71)) r->authn=10;
    } else if (!strcasecmp(key,"Content-Length")) {
        r->framing++;
        if (strtoull(value,NULL,10)>LIMIT) r->error=413;
    } else if (!strcasecmp(key,"Transfer-Encoding")) {
        if (strcasecmp(value,"chunked")) r->error=400;
        r->chunked++;
    } else if (!strcasecmp(key,"Content-Type")) {
        if (++r->media>1 || !json_media(value)) r->error=415;
    } else if (!strcasecmp(key,"Content-Encoding")) {
        if (++r->encoded>1 || strcasecmp(value,"identity")) r->error=415;
    }
    return MHD_YES;
}

static enum MHD_Result reply(struct MHD_Connection *c,int status,const char *body) {
    if (status>299 && status!=405) stats.refusals++;
    struct MHD_Response *res = MHD_create_response_from_buffer(strlen(body),
                                (void *)body,MHD_RESPMEM_MUST_COPY);
    if (!res) return MHD_NO;
    MHD_add_response_header(res,"Connection","close");
    MHD_add_response_header(res,"Content-Type","application/json");
    MHD_add_response_header(res,"Cache-Control","no-store");
    if (status==401) MHD_add_response_header(res,"WWW-Authenticate","Bearer");
    if (status==405) MHD_add_response_header(res,"Allow",body[0]=='P'?"POST":"GET");
    if (status==429 || status==503) MHD_add_response_header(res,"Retry-After","1");
    enum MHD_Result result = MHD_queue_response(c,status,res);
    MHD_destroy_response(res);
    return result;
}

static enum MHD_Result deny(struct MHD_Connection *c, int code) {
    return reply(c,code,"{\"message\":\"Bad trace request\"}");
}

static enum MHD_Result receive(void *cls, struct MHD_Connection *c, const char *url,
        const char *method, const char *version, const char *upload, size_t *size, void **ctx) {
    (void)cls; (void)version;
    Request *r = *ctx;
    if (!r) {
        *ctx = r = calloc(1,sizeof *r);
        if (!r) return MHD_NO;
        r->start = millis(CLOCK_MONOTONIC);
        bool get = !strcmp(method,"GET"), post = !strcmp(method,"POST");
        bool health = !strcmp(url,"/healthz"), ready = !strcmp(url,"/readyz");
        bool metrics = !strcmp(url,"/metrics"), traces = !strcmp(url,"/v1/traces");
        MHD_get_connection_values(c,MHD_HEADER_KIND,inspect,r);
        if (r->framing + r->chunked > 1) return deny(c,400);
        if (!(get && (health || ready)) && r->authn!=1) return deny(c,401);
        if (!traces && !metrics && !health && !ready) return deny(c,404);
        if (traces ? !post : !get) return deny(c,405);
        if (health) return reply(c,200,"{\"status\":\"ok\"}");
        if (ready) return shutdown_flag || capacity()!=200 ?
            reply(c,503,"{\"status\":\"unavailable\"}") : reply(c,200,"{\"status\":\"ready\"}");
        if (metrics) {
            char out[512];
            capacity();
            snprintf(out,sizeof out,
                "{\"accepted\":%ld,\"rejected\":%ld,\"redacted\":%ld,\"retries\":%ld,"
                "\"downstreamRejected\":%ld,\"quarantined\":%ld,\"refusals\":%ld,"
                "\"occupied\":%d,\"slots\":%d}",
                stats.accepted,stats.rejected,stats.redacted,stats.retries,stats.downstream,
                stats.quarantined,stats.refusals,occupied,slots);
            return reply(c,200,out);
        }
        if (r->start-window>=1000) {
            window += (r->start-window)/1000*1000;
            requests = 0;
        }
        if (++requests>100) return deny(c,429);
        if (!r->media || r->error) return deny(c,r->error?r->error:415);
        r->body = malloc(LIMIT);
        return r->body ? MHD_YES : deny(c,503);
    }
    if (millis(CLOCK_MONOTONIC)-r->start>=5000) r->error=408;
    if (*size) {
        if (*size > LIMIT-r->len) r->error=413;
        if (!r->error) {
            memcpy(r->body+r->len,upload,*size);
            r->len += *size;
        }
        *size=0;
        return MHD_YES;
    }
    if (r->error) return deny(c,r->error);
    if (pending) return deny(c,429);
    if (shutdown_flag) return deny(c,503);
    digits(record->length,7,r->len);
    memcpy(record->input,r->body,r->len);
    MHD_suspend_connection(c);
    pending=c;
    return MHD_YES;
}

static void finish(void *cls,struct MHD_Connection *c,void **ctx,
                   enum MHD_RequestTerminationCode code) {
    (void)cls; (void)c; (void)code;
    Request *r=*ctx;
    if (r) free(r->body);
    free(r);
}

static void commit(Record *r,int code) {
    unsigned accepted=decimal(r->accepted,3), rejected=decimal(r->rejected,3);
    stats.rejected+=rejected;
    if (code==200 && accepted) {
        code=capacity();
        if (code==200 && !store(r->output,decimal(r->size,7),accepted)) code=503;
        if (code==200) {
            stats.accepted+=accepted;
            stats.redacted+=decimal(r->redacted,3);
        }
    }
    MHD_resume_connection(pending);
    if (code!=200) deny(pending,code);
    else if (!rejected) reply(pending,200,"{}");
    else {
        char text[180];
        snprintf(text,sizeof text,
            "{\"partialSuccess\":{\"rejectedSpans\":\"%u\","
            "\"errorMessage\":\"Check service, span identifiers and values\"}}",rejected);
        reply(pending,200,text);
    }
    pending=NULL;
}

static size_t response_bytes(char *p,size_t count,size_t len,void *ctx) {
    (void)ctx;
    size_t n = count*len;
    if (http!=200 || n>sizeof response-used) return 0;
    memcpy(response+used,p,n);
    used+=n;
    return n;
}

static size_t response_header(char *p,size_t count,size_t len,void *ctx) {
    (void)ctx;
    size_t n=count*len;
    if (n>5 && !strncmp(p,"HTTP/",5))
        curl_easy_getinfo(transfer,CURLINFO_RESPONSE_CODE,&http);
    if (n>17 && !strncasecmp(p,"Content-Encoding:",17)) invalid=true;
    if (n>12 && n<128 && !strncasecmp(p,"Retry-After:",12)) {
        char value[128]={0};
        memcpy(value,p+12,n-12);
        value[strcspn(value,"\r\n")]=0;
        char *s=value;
        while (*s==' ' || *s=='\t') ++s;
        if (*s && strspn(s,"0123456789")==strlen(s)) {
            uint64_t secs=strtoull(s,NULL,10);
            if (secs<UINT64_MAX/2000) retry_after=secs*1000;
        } else {
            time_t when=curl_getdate(s,NULL), now=time(NULL);
            if (when>now && (uint64_t)(when-now)<UINT64_MAX/2000)
                retry_after=(uint64_t)(when-now)*1000;
        }
    }
    return n;
}

static int advance(Record *r,Event *event) {
    if (!transfer) {
        int next=choose(payload);
        if (next<=0) return next;
        transfer = curl_easy_init();
        if (!transfer) return -1;
        retry_after=0; used=0; invalid=false; http=0;
#define SET(option,value) if (curl_easy_setopt(transfer,CURLOPT_##option,value)) return -1
        SET(URL,endpoint);
        SET(HTTPHEADER,headers);
        SET(PROXY,"");
        SET(POSTFIELDS,payload);
        SET(POSTFIELDSIZE,(long)active->size);
        SET(TIMEOUT_MS,5000L);
        SET(NOSIGNAL,1L);
        SET(SSL_VERIFYPEER,1L);
        SET(SSL_VERIFYHOST,2L);
        SET(FOLLOWLOCATION,0L);
        SET(WRITEFUNCTION,response_bytes);
        SET(HEADERFUNCTION,response_header);
#undef SET
        if (curl_multi_add_handle(multi,transfer)) return -1;
    }
    int remaining;
    if (curl_multi_perform(multi,&remaining)) return -1;
    CURLMsg *msg=curl_multi_info_read(multi,&remaining);
    if (!msg) return 0;
    char *mime=NULL;
    curl_easy_getinfo(transfer,CURLINFO_RESPONSE_CODE,&http);
    curl_easy_getinfo(transfer,CURLINFO_CONTENT_TYPE,&mime);
    CURLcode result=msg->data.result;
    if (!http || http==200) {
        switch (result) {
            case CURLE_OK:
                if (!json_media(mime) || invalid) http=-1;
                break;
            case CURLE_COULDNT_CONNECT: case CURLE_COULDNT_RESOLVE_HOST:
            case CURLE_OPERATION_TIMEDOUT: case CURLE_RECV_ERROR:
            case CURLE_SEND_ERROR: case CURLE_GOT_NOTHING:
            case CURLE_PARTIAL_FILE: http=0; break;
            default: http=-1;
        }
    }
    if (http==200) {
        digits(r->length,7,used);
        memcpy(r->input,response,used);
    }
    *event=(Event){2,http,active->attempts,active->spans};
    curl_multi_remove_handle(multi,transfer);
    curl_easy_cleanup(transfer);
    transfer=NULL;
    return 1;
}

static int open_server(Record *r) {
    if (curl_global_init(CURL_GLOBAL_DEFAULT)) return -1;
    int rc=configure(r);
    if (rc) return rc;
    if (endpoint) {
        multi=curl_multi_init();
        headers=curl_slist_append(NULL,bearer);
        headers=curl_slist_append(headers,"Content-Type: application/json");
        if (!multi || !headers) return -1;
    }
    struct sockaddr_in address={.sin_family=AF_INET,.sin_port=htons(4318),
        .sin_addr.s_addr=htonl(INADDR_LOOPBACK)};
    signal(SIGINT,stop); signal(SIGTERM,stop); signal(SIGPIPE,SIG_IGN);
    daemon_http=MHD_start_daemon(MHD_ALLOW_SUSPEND_RESUME,4318,NULL,NULL,receive,NULL,
        MHD_OPTION_SOCK_ADDR,&address,MHD_OPTION_NOTIFY_COMPLETED,finish,NULL,
        MHD_OPTION_CONNECTION_LIMIT,8u,MHD_OPTION_CONNECTION_TIMEOUT,5u,
        MHD_OPTION_CONNECTION_MEMORY_LIMIT,(size_t)16384,MHD_OPTION_END);
    window=millis(CLOCK_MONOTONIC);
    return daemon_http ? 0 : -1;
}

static int loop(Record *r,Event *event) {
    if (event->type==0) {
        record=r;
        int rc=open_server(r);
        if (rc) return rc;
    } else if (event->type==1) commit(r,event->status);
    else if (!outcome(event->type,decimal(r->rejected,3),retry_after)) return -1;
    while (!shutdown_flag) {
        if (endpoint) {
            int rc=advance(r,event);
            if (rc) return rc<0 ? -1 : 2;
        }
        if (MHD_run_wait(daemon_http,transfer?2:20)!=MHD_YES) return -1;
        if (pending) return 1;
    }
    return 0;
}

int CCIO(Record *r,Event *event) {
    event->type=loop(r,event);
    if (event->type<=0) {
        if (daemon_http) MHD_stop_daemon(daemon_http);
        if (transfer) {
            curl_multi_remove_handle(multi,transfer);
            curl_easy_cleanup(transfer);
        }
        if (multi) curl_multi_cleanup(multi);
        curl_slist_free_all(headers);
        curl_global_cleanup();
        fprintf(stderr,"{\"event\":\"stop\",\"operation\":\"run\",\"code\":%d,"
                "\"time\":%ld}\n",-event->type,(long)time(NULL));
    }
    return 0;
}
