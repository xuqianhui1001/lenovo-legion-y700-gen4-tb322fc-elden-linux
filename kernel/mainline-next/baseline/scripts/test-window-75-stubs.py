#!/usr/bin/env python3
"""Host-only stub checks for the fixed 7.5 window (W) role/battmgr changes.

Reads the read-only object repository (or a supplied tree), extracts the actual
functions from W, and compiles them with minimal stubs. No kernel tree is
modified, no module is built, and no USB/power hardware or I/O is touched.
"""
import argparse
import hashlib
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[4]
DEFAULT_REPO = ROOT / 'kernel/cache/src/elden-75-window'
W_COMMIT = '9766fd32f9030364d00c436628d95874263870c5'
W_TREE = '4f8a1addca9ea51435575daea93e4567894b89ed'


def read_source(repo, tree, commit, rel):
    if tree is not None:
        return (tree / rel).read_text()
    run = subprocess.run(['git', '-C', str(repo), 'show', f'{commit}:{rel}'],
                         capture_output=True, text=True, check=False)
    if run.returncode:
        raise SystemExit(f'cannot read {rel} from {commit}: {run.stderr.strip()}')
    return run.stdout


def extract(text, needle, rel):
    start = text.find(needle)
    if start < 0:
        raise SystemExit(f'missing function {needle!r} in {rel}')
    if text.find(needle, start + 1) >= 0:
        raise SystemExit(f'ambiguous function {needle!r} in {rel}')
    end = text.find('\n}', start)
    if end < 0:
        raise SystemExit(f'unterminated function {needle!r} in {rel}')
    return text[start:end + 2] + '\n'


def compile_run(name, source, checks, cc, tmp):
    path = Path(tmp) / (name + '.c')
    exe = Path(tmp) / name
    path.write_text(source + checks)
    subprocess.run([cc, '-std=c11', '-Wall', '-Wextra', '-Werror',
                    '-Wno-unused-function', '-Wno-unused-parameter',
                    '-o', str(exe), str(path)], check=True)
    out = subprocess.run([str(exe)], capture_output=True, text=True)
    if out.returncode:
        print(f'[{name}] rc={out.returncode} stderr={out.stderr}', file=sys.stderr)
        print(f'[{name}] stdout={out.stdout}', file=sys.stderr)
        raise SystemExit(1)
    print(f'[{name}]')
    print(out.stdout.rstrip())


DWC3_PRELUDE = r'''
#include <assert.h>
#include <errno.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

typedef uint32_t u32;
typedef struct { int depth; } spinlock_t;
typedef struct { int depth; } mutex_t;
static inline void mutex_lock(mutex_t *m) { assert(m->depth++ == 0); }
static inline void mutex_unlock(mutex_t *m) { assert(--m->depth == 0); }
#define spin_lock_irqsave(l, f) do { (f) = 0; (void)(l); } while (0)
#define spin_unlock_irqrestore(l, f) do { (void)(l); (void)(f); } while (0)
#define READ_ONCE(x) (x)
#define WRITE_ONCE(x, v) ((x) = (v))

enum usb_role { USB_ROLE_NONE, USB_ROLE_HOST, USB_ROLE_DEVICE };
enum usb_dr_mode { USB_DR_MODE_UNKNOWN, USB_DR_MODE_HOST, USB_DR_MODE_PERIPHERAL, USB_DR_MODE_OTG };
#define DWC3_GCTL_PRTCAP_HOST 1
#define DWC3_GCTL_PRTCAP_DEVICE 2
#define DWC3_GCTL_PRTCAP_OTG 3
#define DWC3_GCTL 1
#define DWC3_DSTS 2
#define DWC3_GUCTL3 3
#define DWC3_GCTL_CORESOFTRESET 1
#define DWC3_GUCTL3_SPLITDISABLE 1
#define PHY_MODE_USB_HOST 1
#define PHY_MODE_USB_DEVICE 2
#define DWC3 1
#define DWC31 2
#define DWC3_IP_IS(x) 0
#define DWC3_VER_IS_PRIOR(x, y) 0
#define DWC3_OTG_ROLE_IDLE 0

struct device { int dummy; };
struct work_struct { struct dwc3 *dwc; };
struct gpio_desc { int dummy; };
struct phy { int dummy; };
struct usb_phy { void *otg; };
struct extcon_dev { int dummy; };
struct usb_role_switch { void *data; };
struct dwc3;
struct dwc3_glue_ops { int (*pre_set_role)(struct dwc3 *dwc, enum usb_role role); };
struct dwc3_role_port {
    struct dwc3 *dwc;
    struct usb_role_switch *sw;
    void *fwnode;
    enum usb_role role;
    int state;
};
struct dwc3_role_mux {
    struct gpio_desc *select;
    mutex_t lock;
    struct dwc3_role_port ports[2];
    enum usb_role desired_role;
    int desired_port;
    int active_port;
    int error;
    bool stopping;
};
struct dwc3 {
    struct device *dev;
    mutex_t mutex;
    spinlock_t lock;
    u32 current_dr_role, desired_dr_role, desired_otg_role;
    struct work_struct drd_work;
    enum usb_role requested_role;
    bool requested_role_pending;
    struct extcon_dev *edev;
    struct dwc3_role_mux *role_mux;
    enum usb_dr_mode role_switch_default_mode, dr_mode;
    struct dwc3_glue_ops *glue_ops;
    struct phy *usb2_generic_phy[2], *usb3_generic_phy[2];
    int num_usb2_ports, num_usb3_ports;
    struct usb_phy *usb2_phy;
    bool dis_split_quirk;
};
#define work_to_dwc(w) ((w)->dwc)

static struct device dev_dummy;
static struct phy phy_dummy;
static struct usb_phy usb_phy_dummy;
static int wq_dummy;
#define system_freezable_wq (&wq_dummy)
static char logbuf[4096];
static int nlog;
static void ev(const char *s)
{
    int n = snprintf(logbuf + nlog, sizeof(logbuf) - nlog, "%s%s", nlog ? "," : "", s);
    assert(n > 0 && nlog + n < (int)sizeof(logbuf));
    nlog += n;
}
static int pre_calls, pre_ret, pre_last = -1;
static int pm_get_ret, pm_gets, pm_puts;
static int dev_errs, host_exits, gadget_exits, host_inits, gadget_inits;
static int halt_ret, gpio_ret, gpio_calls, gpio_last = -1;
static int set_prtcap_calls, set_prtcap_last = -1;
static int host_init_ret, gadget_init_ret, phy_ret, core_reset_ret;
static int queue_calls;

static int dwc3_pre_set_role(struct dwc3 *dwc, enum usb_role role);
static int queue_work(void *wq, struct work_struct *work);
static void flush_work(struct work_struct *work);

static void reset_state(struct dwc3 *d, struct dwc3_role_mux *mux)
{
    memset(d, 0, sizeof(*d));
    if (mux)
        memset(mux, 0, sizeof(*mux));
    d->dev = &dev_dummy;
    d->usb2_phy = &usb_phy_dummy;
    d->usb2_generic_phy[0] = &phy_dummy;
    d->usb3_generic_phy[0] = &phy_dummy;
    d->num_usb2_ports = 1;
    d->num_usb3_ports = 1;
    d->dr_mode = USB_DR_MODE_OTG;
    d->role_switch_default_mode = USB_DR_MODE_PERIPHERAL;
    d->drd_work.dwc = d;
    logbuf[0] = '\0';
    nlog = 0;
    pre_calls = pm_gets = pm_puts = dev_errs = 0;
    host_exits = gadget_exits = host_inits = gadget_inits = 0;
    gpio_calls = set_prtcap_calls = queue_calls = 0;
    gpio_last = set_prtcap_last = pre_last = -1;
    pre_ret = pm_get_ret = halt_ret = gpio_ret = 0;
    host_init_ret = gadget_init_ret = phy_ret = core_reset_ret = 0;
}

static int dwc3_pre_set_role(struct dwc3 *dwc, enum usb_role role)
{
    (void)dwc;
    pre_calls++;
    pre_last = role;
    ev(role == USB_ROLE_HOST ? "pre:H" : role == USB_ROLE_DEVICE ? "pre:D" : "pre:N");
    return pre_ret;
}
static int pm_runtime_resume_and_get(struct device *dev)
{
    (void)dev;
    pm_gets++;
    ev("pm_get");
    return pm_get_ret;
}
static void pm_runtime_put_autosuspend(struct device *dev)
{
    (void)dev;
    pm_puts++;
    ev("pm_put");
}
static void dev_err(struct device *dev, const char *fmt, ...)
{
    (void)dev;
    (void)fmt;
    dev_errs++;
}
static void dwc3_otg_update(struct dwc3 *dwc, int on) { (void)dwc; (void)on; ev("otg_update"); }
static void dwc3_otg_exit(struct dwc3 *dwc) { (void)dwc; ev("otg_exit"); }
static void dwc3_otg_init(struct dwc3 *dwc) { (void)dwc; ev("otg_init"); }
static void dwc3_host_exit(struct dwc3 *dwc) { (void)dwc; host_exits++; ev("host_exit"); }
static void dwc3_gadget_exit(struct dwc3 *dwc) { (void)dwc; gadget_exits++; ev("gadget_exit"); }
static void dwc3_event_buffers_cleanup(struct dwc3 *dwc) { (void)dwc; ev("evbuf_cleanup"); }
static void dwc3_event_buffers_setup(struct dwc3 *dwc) { (void)dwc; ev("evbuf_setup"); }
static int dwc3_host_init(struct dwc3 *dwc) { (void)dwc; host_inits++; ev("host_init"); return host_init_ret; }
static int dwc3_gadget_init(struct dwc3 *dwc) { (void)dwc; gadget_inits++; ev("gadget_init"); return gadget_init_ret; }
static int dwc3_core_soft_reset(struct dwc3 *dwc) { (void)dwc; ev("core_reset"); return core_reset_ret; }
static int dwc3_check_halted(struct dwc3 *dwc) { (void)dwc; ev("check_halted"); return halt_ret; }
static void dwc3_set_prtcap(struct dwc3 *dwc, u32 mode, bool on) { (void)dwc; (void)on; set_prtcap_calls++; set_prtcap_last = (int)mode; ev("set_prtcap"); }
static int gpiod_direction_output(struct gpio_desc *desc, int value) { (void)desc; gpio_calls++; gpio_last = value; ev("gpio"); return gpio_ret; }
static int phy_set_mode(struct phy *phy, int mode) { (void)phy; (void)mode; ev("phy"); return phy_ret; }
static int otg_set_vbus(void *otg, bool on) { (void)otg; (void)on; ev("vbus"); return 0; }
static u32 dwc3_readl(struct dwc3 *dwc, u32 off) { (void)dwc; (void)off; return 0; }
static void dwc3_writel(struct dwc3 *dwc, u32 off, u32 val) { (void)dwc; (void)off; (void)val; }
static void msleep(unsigned int ms) { (void)ms; }
static void *usb_role_switch_get_drvdata(struct usb_role_switch *sw) { return sw->data; }
'''

DWC3_MAIN = r'''
static void __dwc3_set_mode(struct work_struct *work);
static int queue_work(void *wq, struct work_struct *work)
{
    (void)wq;
    queue_calls++;
    ev("queue");
    __dwc3_set_mode(work);
    return 1;
}
static void flush_work(struct work_struct *work) { (void)work; }

int main(void)
{
    struct dwc3 d;
    struct dwc3_role_mux mux;
    struct work_struct work;
    struct usb_role_switch sw;
    struct dwc3_glue_ops ops = { .pre_set_role = dwc3_pre_set_role };

    /* 1. Non-mux async role switch: pre_set_role error is logged, not returned
     *    to the usb_role_switch_set_role() caller, and host_exit is skipped. */
    reset_state(&d, &mux);
    d.glue_ops = &ops;
    d.current_dr_role = DWC3_GCTL_PRTCAP_HOST;
    d.role_switch_default_mode = USB_DR_MODE_PERIPHERAL;
    pre_ret = -EIO;
    sw.data = &d;
    work.dwc = &d;
    assert(dwc3_usb_role_switch_set(&sw, USB_ROLE_DEVICE) == 0);
    assert(queue_calls == 1 && pre_calls == 1 && pre_last == USB_ROLE_DEVICE);
    assert(host_exits == 0 && dev_errs == 1 && pm_gets == 1 && pm_puts == 1);
    assert(d.current_dr_role == DWC3_GCTL_PRTCAP_HOST && !d.mutex.depth);
    assert(strcmp(logbuf, "queue,pm_get,pre:D,pm_put") == 0);
    puts("dwc3 non-mux: glue -EIO logged, setter rc=0, no host teardown");

    /* 2. Non-mux success: glue notification happens before old-role teardown. */
    reset_state(&d, &mux);
    d.glue_ops = &ops;
    d.current_dr_role = DWC3_GCTL_PRTCAP_HOST;
    sw.data = &d;
    work.dwc = &d;
    assert(dwc3_usb_role_switch_set(&sw, USB_ROLE_DEVICE) == 0);
    assert(pre_calls == 1 && pre_last == USB_ROLE_DEVICE && host_exits == 1 && gadget_inits == 1);
    assert(set_prtcap_last == DWC3_GCTL_PRTCAP_DEVICE && pm_gets == 1 && pm_puts == 1);
    assert(strstr(logbuf, "queue,pm_get,pre:D,host_exit,") == logbuf);
    puts("dwc3 non-mux: pre_set_role precedes host_exit and succeeds");

    /* 3. Non-mux set_mode (no role notification) does not call glue. */
    reset_state(&d, &mux);
    d.glue_ops = &ops;
    d.current_dr_role = DWC3_GCTL_PRTCAP_HOST;
    dwc3_set_mode(&d, DWC3_GCTL_PRTCAP_DEVICE);
    assert(pre_calls == 0 && host_exits == 1 && d.requested_role_pending == false);
    puts("dwc3 non-mux: set_mode() queues mode without pre_set_role");

    /* Mux setup: port 0 initially HOST/active, port 1 free. */
    reset_state(&d, &mux);
    d.glue_ops = &ops;
    d.role_mux = &mux;
    mux.ports[0].dwc = &d;
    mux.ports[1].dwc = &d;
    sw.data = &mux.ports[0];
    work.dwc = &d;
    mux.select = &(struct gpio_desc){0};
    mux.desired_port = 0;
    mux.active_port = 0;
    mux.desired_role = USB_ROLE_HOST;
    mux.ports[0].role = USB_ROLE_HOST;
    d.current_dr_role = DWC3_GCTL_PRTCAP_HOST;

    /* 4. Same role, same port: setter short-circuits, no queue/callback. */
    assert(dwc3_mux_role_set(&sw, USB_ROLE_HOST) == 0);
    assert(queue_calls == 0 && pre_calls == 0 && gpio_calls == 0);
    puts("dwc3 mux: same role/port returns 0 without notification");

    /* 5. Same role, different port: stop old host, notify once, then mux GPIO. */
    reset_state(&d, &mux);
    d.glue_ops = &ops;
    d.role_mux = &mux;
    mux.ports[0].dwc = &d;
    mux.ports[1].dwc = &d;
    sw.data = &mux.ports[1];
    work.dwc = &d;
    mux.select = &(struct gpio_desc){0};
    mux.desired_port = 0;
    mux.active_port = 0;
    mux.desired_role = USB_ROLE_HOST;
    mux.ports[0].role = USB_ROLE_NONE;
    mux.ports[1].role = USB_ROLE_HOST;
    d.current_dr_role = DWC3_GCTL_PRTCAP_HOST;
    assert(dwc3_mux_role_set(&sw, USB_ROLE_HOST) == 0);
    assert(queue_calls == 1 && pre_calls == 1 && pre_last == USB_ROLE_HOST);
    assert(host_exits == 1 && host_inits == 1 && gpio_calls == 1 && gpio_last == 1);
    assert(mux.active_port == 1 && mux.desired_port == 1 && mux.error == 0 && !mux.lock.depth);
    assert(strcmp(logbuf, "queue,pm_get,host_exit,check_halted,pre:H,gpio,set_prtcap,phy,phy,host_init,vbus,pm_put") == 0);
    puts("dwc3 mux: same role/port swap stops host, pre_set_role once, GPIO after stop");

    /* 6. Different role on same port: stop host, notify DEVICE, no GPIO. */
    reset_state(&d, &mux);
    d.glue_ops = &ops;
    d.role_mux = &mux;
    mux.ports[0].dwc = &d;
    mux.ports[1].dwc = &d;
    sw.data = &mux.ports[0];
    work.dwc = &d;
    mux.select = &(struct gpio_desc){0};
    mux.desired_port = 0;
    mux.active_port = 0;
    mux.desired_role = USB_ROLE_HOST;
    mux.ports[0].role = USB_ROLE_DEVICE;
    d.current_dr_role = DWC3_GCTL_PRTCAP_HOST;
    assert(dwc3_mux_role_set(&sw, USB_ROLE_DEVICE) == 0);
    assert(pre_calls == 1 && pre_last == USB_ROLE_DEVICE && host_exits == 1 && gadget_inits == 1);
    assert(gpio_calls == 0 && set_prtcap_last == DWC3_GCTL_PRTCAP_DEVICE && mux.error == 0);
    assert(strcmp(logbuf, "queue,pm_get,host_exit,check_halted,pre:D,set_prtcap,core_reset,vbus,phy,phy,evbuf_setup,gadget_init,pm_put") == 0);
    puts("dwc3 mux: role change stops host, pre_set_role DEVICE, no GPIO");

    /* 7. Mux glue failure propagates to the setter and latches mux->error. */
    reset_state(&d, &mux);
    d.glue_ops = &ops;
    d.role_mux = &mux;
    mux.ports[0].dwc = &d;
    mux.ports[1].dwc = &d;
    sw.data = &mux.ports[0];
    work.dwc = &d;
    mux.select = &(struct gpio_desc){0};
    mux.desired_port = 0;
    mux.active_port = 0;
    mux.desired_role = USB_ROLE_HOST;
    mux.ports[0].role = USB_ROLE_DEVICE;
    d.current_dr_role = DWC3_GCTL_PRTCAP_HOST;
    pre_ret = -EIO;
    assert(dwc3_mux_role_set(&sw, USB_ROLE_DEVICE) == -EIO);
    assert(pre_calls == 1 && mux.error == -EIO && d.current_dr_role == 0 && !mux.lock.depth);
    assert(strstr(logbuf, "pre:D") != NULL && strstr(logbuf, "set_prtcap") == NULL);
    /* The latched error rejects the next request before PM or notification. */
    pre_ret = 0;
    assert(dwc3_mux_role_set(&sw, USB_ROLE_DEVICE) == -EIO);
    assert(pre_calls == 1 && queue_calls == 1 && pm_gets == 1 && pm_puts == 1);
    puts("dwc3 mux: glue failure returned to setter, latched, next request rejected");

    /* 8. Worker same role/port branch (from other paths) notifies once. */
    reset_state(&d, &mux);
    d.glue_ops = &ops;
    d.role_mux = &mux;
    work.dwc = &d;
    mux.desired_port = 0;
    mux.active_port = 0;
    mux.desired_role = USB_ROLE_HOST;
    d.current_dr_role = DWC3_GCTL_PRTCAP_HOST;
    d.desired_dr_role = DWC3_GCTL_PRTCAP_HOST;
    d.requested_role_pending = true;
    __dwc3_set_mode(&work);
    assert(pre_calls == 1 && pre_last == USB_ROLE_HOST && host_exits == 0 && gpio_calls == 0);
    assert(strcmp(logbuf, "pm_get,pre:H,pm_put") == 0);
    puts("dwc3 mux worker: same role/port notifies once without teardown");

    /* 9. Pre-existing mux error skips PM and notification. */
    reset_state(&d, &mux);
    d.glue_ops = &ops;
    d.role_mux = &mux;
    work.dwc = &d;
    mux.error = -ESHUTDOWN;
    __dwc3_set_mode(&work);
    assert(pre_calls == 0 && pm_gets == 0 && pm_puts == 0 && mux.error == -ESHUTDOWN);
    puts("dwc3 mux worker: latched error skips PM and notification");
}
'''

QCOM_PRELUDE = r'''
#include <assert.h>
#include <errno.h>
#include <stdbool.h>
#include <stdio.h>
enum usb_role { USB_ROLE_NONE, USB_ROLE_HOST, USB_ROLE_DEVICE };
struct dwc3_qcom { int resume, overrides, busy, put; bool enabled; };
struct dwc3 { struct dwc3_qcom *parent; };
#define to_dwc3_qcom(d) ((d)->parent)
#define pm_runtime_resume_and_get(dev) (qcom->resume)
#define pm_runtime_mark_last_busy(dev) (qcom->busy++)
#define pm_runtime_put_sync(dev) (qcom->put++)
static void dwc3_qcom_vbus_override_enable(struct dwc3_qcom *p, bool enable)
{
    p->overrides++;
    p->enabled = enable;
}
'''

QCOM_MAIN = r'''
int main(void)
{
    struct dwc3_qcom q = { .resume = -EIO };
    struct dwc3 d = { &q };
    assert(dwc3_qcom_set_role_notifier(&d, USB_ROLE_DEVICE) == -EIO);
    assert(!q.overrides && !q.busy && !q.put);
    q.resume = 1;
    assert(!dwc3_qcom_set_role_notifier(&d, USB_ROLE_DEVICE) && q.enabled);
    q.resume = 0;
    /* Duplicate notification is not cached/filtered by current_role. */
    assert(!dwc3_qcom_set_role_notifier(&d, USB_ROLE_DEVICE) && q.enabled);
    assert(!dwc3_qcom_set_role_notifier(&d, USB_ROLE_NONE) && !q.enabled);
    assert(!dwc3_qcom_set_role_notifier(&d, USB_ROLE_HOST) && !q.enabled);
    assert(q.overrides == 4 && q.busy == 4 && q.put == 4);
    puts("DWC3 glue: PM failure, device/device/none/host, balanced puts, no role cache");
}
'''

BATTMGR_PRELUDE = r'''
#include <assert.h>
#include <errno.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

typedef struct { int depth; } mutex_t;
static inline void mutex_lock(mutex_t *m) { assert(m->depth++ == 0); }
static inline void mutex_unlock(mutex_t *m) { assert(--m->depth == 0); }
typedef uint32_t __le32;
#define cpu_to_le32(x) ((__le32)(x))
#define container_of(ptr, type, member) ((type *)((char *)(ptr) - offsetof(type, member)))
#define PMIC_GLINK_OWNER_BATTMGR 1
#define PMIC_GLINK_NOTIFY 2
#define BATTMGR_REQUEST_NOTIFICATION 3
enum power_supply_property { POWER_SUPPLY_PROP_INPUT_CURRENT_LIMIT, OTHER };
union power_supply_propval { int intval; };
enum { QCOM_BATTMGR_SM8750, QCOM_BATTMGR_SM8350 };
enum { BATTMGR_USB_PROPERTY_GET, BATTMGR_USB_PROPERTY_SET, USB_ADAP_TYPE, USB_INPUT_CURR_LIMIT };
enum { POWER_SUPPLY_USB_TYPE_SDP, POWER_SUPPLY_USB_TYPE_CDP, POWER_SUPPLY_USB_TYPE_PD, DCP };
enum { SERVREG_SERVICE_STATE_DOWN, SERVREG_SERVICE_STATE_UP };
struct pmic_glink_hdr { __le32 owner, type, opcode; };
struct qcom_battmgr_enable_request { struct pmic_glink_hdr hdr; };
struct work_struct { int id; };
struct device { int dummy; };
struct qcom_battmgr {
    struct device *dev;
    mutex_t lock;
    int variant, reads, writes, get_rc, set_rc;
    bool service_up;
    struct { int usb_type, requested_current_limit; bool current_limit_set; } usb;
    struct work_struct enable_work;
};
struct power_supply { struct qcom_battmgr *mgr; };
#define power_supply_get_drvdata(p) ((p)->mgr)
static struct device dev_dummy;
static int req_calls, req_ret, dev_errs, dev_warns, scheduled;

static int qcom_battmgr_request(struct qcom_battmgr *m, void *req, size_t len);
static bool schedule_work(struct work_struct *w);
static int qcom_battmgr_set_usb_current_limit(struct qcom_battmgr *battmgr, int ua);

static int qcom_battmgr_request(struct qcom_battmgr *m, void *req, size_t len)
{
    (void)m;
    (void)req;
    (void)len;
    req_calls++;
    return req_ret;
}
static bool schedule_work(struct work_struct *w)
{
    (void)w;
    scheduled++;
    return true;
}
static void dev_err(struct device *dev, const char *fmt, ...) { (void)dev; (void)fmt; dev_errs++; }
static void dev_warn(struct device *dev, const char *fmt, ...) { (void)dev; (void)fmt; dev_warns++; }
static int qcom_battmgr_request_property(struct qcom_battmgr *m, int op, int prop, int val)
{
    assert(m->lock.depth == 1);
    if (op == BATTMGR_USB_PROPERTY_GET) {
        assert(prop == USB_ADAP_TYPE && !val);
        m->reads++;
        return m->get_rc;
    }
    assert(op == BATTMGR_USB_PROPERTY_SET && prop == USB_INPUT_CURR_LIMIT && val == 123);
    m->writes++;
    return m->set_rc;
}
'''

BATTMGR_MAIN = r'''
static void reset_battmgr(struct qcom_battmgr *b, int variant)
{
    memset(b, 0, sizeof(*b));
    b->dev = &dev_dummy;
    b->variant = variant;
    req_calls = req_ret = dev_errs = dev_warns = scheduled = 0;
}

int main(void)
{
    struct qcom_battmgr b = { 0 };
    struct power_supply p = { &b };
    union power_supply_propval v = { 0 };

    #define set() qcom_battmgr_usb_set_property(&p, POWER_SUPPLY_PROP_INPUT_CURRENT_LIMIT, &v)
    reset_battmgr(&b, QCOM_BATTMGR_SM8750);
    v.intval = -1;
    assert(set() == -EAGAIN && !b.lock.depth);
    b.service_up = true;
    assert(set() == -EINVAL);
    v.intval = 123;
    assert(qcom_battmgr_usb_set_property(&p, OTHER, &v) == -EINVAL);
    assert(!b.reads && !b.writes);
    b.get_rc = -EIO;
    assert(set() == -EIO);
    b.get_rc = 1;
    assert(set() == -EREMOTEIO);
    b.get_rc = 0;
    b.usb.usb_type = DCP;
    assert(set() == -EINVAL && b.reads == 3 && !b.writes);
    b.usb.usb_type = POWER_SUPPLY_USB_TYPE_PD;
    b.set_rc = -ETIMEDOUT;
    assert(set() == -ETIMEDOUT && !b.usb.current_limit_set && !b.lock.depth);
    b.set_rc = 0;
    for (int i = POWER_SUPPLY_USB_TYPE_SDP; i <= POWER_SUPPLY_USB_TYPE_PD; i++) {
        b.usb.usb_type = i;
        b.usb.current_limit_set = false;
        assert(!set() && b.usb.current_limit_set && b.usb.requested_current_limit == 123);
    }
    assert(b.reads == 7 && b.writes == 4 && !b.lock.depth);
    assert(qcom_battmgr_usb_is_writeable(&p, POWER_SUPPLY_PROP_INPUT_CURRENT_LIMIT));
    assert(!qcom_battmgr_usb_is_writeable(&p, OTHER));
    puts("battmgr SM8750: validation, GET/SET errors, DCP refusal, SDP/CDP/PD cache, writable");

    reset_battmgr(&b, QCOM_BATTMGR_SM8350);
    v.intval = 123;
    assert(set() == -EAGAIN && !b.lock.depth && !b.writes);
    b.service_up = true;
    b.set_rc = -ETIMEDOUT;
    assert(set() == -ETIMEDOUT && !b.reads && b.writes == 1 && !b.lock.depth);
    b.set_rc = 0;
    assert(!set() && !b.reads && b.writes == 2 && !b.usb.current_limit_set);
    v.intval = -7;
    assert(set() == -EINVAL && b.writes == 2);
    v.intval = 123;
    assert(qcom_battmgr_usb_set_property(&p, OTHER, &v) == -EINVAL && b.writes == 2);
    assert(qcom_battmgr_usb_is_writeable(&p, POWER_SUPPLY_PROP_INPUT_CURRENT_LIMIT));
    puts("battmgr non-SM8750: writable, service_up -EAGAIN, single SET, error passthrough");

    reset_battmgr(&b, QCOM_BATTMGR_SM8750);
    b.service_up = true;
    b.usb.current_limit_set = true;
    b.usb.requested_current_limit = 123;
    b.usb.usb_type = POWER_SUPPLY_USB_TYPE_PD;
    req_ret = -EIO;
    qcom_battmgr_enable_worker(&b.enable_work);
    assert(req_calls == 1 && !b.reads && !b.writes && dev_errs == 1 && !b.lock.depth);
    reset_battmgr(&b, QCOM_BATTMGR_SM8750);
    b.service_up = true;
    qcom_battmgr_enable_worker(&b.enable_work);
    assert(req_calls == 1 && !b.reads && !b.writes && !dev_warns);
    reset_battmgr(&b, QCOM_BATTMGR_SM8750);
    b.service_up = true;
    b.usb.current_limit_set = true;
    b.usb.requested_current_limit = 123;
    b.usb.usb_type = POWER_SUPPLY_USB_TYPE_CDP;
    qcom_battmgr_enable_worker(&b.enable_work);
    assert(req_calls == 1 && b.reads == 1 && b.writes == 1 && !dev_errs && !dev_warns);
    assert(b.usb.current_limit_set && !b.lock.depth);
    reset_battmgr(&b, QCOM_BATTMGR_SM8750);
    b.service_up = true;
    b.usb.current_limit_set = true;
    b.usb.usb_type = DCP;
    qcom_battmgr_enable_worker(&b.enable_work);
    assert(req_calls == 1 && b.reads == 1 && !b.writes && dev_warns == 1);
    puts("battmgr enable_worker: request failure, no cache, replay success/rejection");

    reset_battmgr(&b, QCOM_BATTMGR_SM8750);
    qcom_battmgr_pdr_notify(&b, SERVREG_SERVICE_STATE_UP);
    assert(b.service_up && scheduled == 1);
    qcom_battmgr_pdr_notify(&b, SERVREG_SERVICE_STATE_DOWN);
    assert(!b.service_up && scheduled == 1);
    puts("battmgr pdr_notify: up schedules enable_worker, down clears service_up");
}
'''


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--repo', type=Path, default=DEFAULT_REPO)
    p.add_argument('--commit', default=W_COMMIT)
    p.add_argument('--tree', type=Path, default=None)
    p.add_argument('--cc', default='cc')
    args = p.parse_args()

    if args.tree is None:
        if not args.repo.is_dir():
            raise SystemExit(f'missing object repository: {args.repo}')
        def git(*a):
            run = subprocess.run(['git', '-C', str(args.repo), *a], capture_output=True, text=True)
            if run.returncode:
                raise SystemExit(run.stderr.strip() or 'git failed')
            return run.stdout.strip()
        if args.commit == W_COMMIT:
            if git('rev-parse', args.commit + '^{tree}') != W_TREE:
                raise SystemExit('W tree SHA mismatch')
        git('cat-file', '-e', args.commit + '^{commit}')
        shown = args.repo.resolve()
        try:
            shown = shown.relative_to(ROOT)
        except ValueError:
            pass
        print(f'object repo={shown} commit={args.commit} tree={git("rev-parse", args.commit + "^{tree}")}')

    src = lambda rel: read_source(args.repo, args.tree, args.commit, rel)
    core = src('drivers/usb/dwc3/core.c')
    core_h = src('drivers/usb/dwc3/core.h')
    drd = src('drivers/usb/dwc3/drd.c')
    qcom = src('drivers/usb/dwc3/dwc3-qcom.c')
    battmgr = src('drivers/power/supply/qcom_battmgr.c')

    # Static assertions on the replacement decisions that host stubs cannot model.
    assert '(*pre_set_role)(struct dwc3 *dwc, enum usb_role role);' in core_h
    assert 'static inline int dwc3_pre_set_role(' in core_h
    assert 'Return zero on success or a negative error on failure.' in core_h
    assert 'current_role' not in qcom
    assert qcom.count('dwc3_qcom_vbus_override_enable(qcom, qcom->mode == USB_DR_MODE_PERIPHERAL);') == 1
    assert 'static void dwc3_qcom_restore_wake_irq_types(void *data)' in qcom
    assert 'IRQ_TYPE_EDGE_FALLING' in qcom and 'IRQ_TYPE_EDGE_RISING' in qcom

    with tempfile.TemporaryDirectory() as tmp:
        dwc3_src = DWC3_PRELUDE + extract(core, 'static void __dwc3_set_mode(', 'core.c') \
            + extract(core, 'static void __dwc3_queue_mode(', 'core.c') \
            + extract(core, 'void dwc3_set_role(', 'core.c') \
            + extract(core, 'void dwc3_set_mode(', 'core.c') \
            + extract(drd, 'static int dwc3_usb_role_switch_set(', 'drd.c') \
            + extract(drd, 'static int dwc3_mux_role_set(', 'drd.c')
        compile_run('dwc3_role', dwc3_src, DWC3_MAIN, args.cc, tmp)

        qcom_src = QCOM_PRELUDE + extract(qcom, 'static int dwc3_qcom_set_role_notifier(', 'dwc3-qcom.c')
        compile_run('qcom_notifier', qcom_src, QCOM_MAIN, args.cc, tmp)

        bat_src = BATTMGR_PRELUDE \
            + extract(battmgr, 'static int qcom_battmgr_set_usb_current_limit(', 'qcom_battmgr.c') \
            + extract(battmgr, 'static int qcom_battmgr_usb_set_property(', 'qcom_battmgr.c') \
            + extract(battmgr, 'static int qcom_battmgr_usb_is_writeable(', 'qcom_battmgr.c') \
            + extract(battmgr, 'static void qcom_battmgr_enable_worker(', 'qcom_battmgr.c') \
            + extract(battmgr, 'static void qcom_battmgr_pdr_notify(', 'qcom_battmgr.c')
        compile_run('battmgr', bat_src, BATTMGR_MAIN, args.cc, tmp)

    sources = {
        'drivers/usb/dwc3/core.c': core,
        'drivers/usb/dwc3/core.h': core_h,
        'drivers/usb/dwc3/drd.c': drd,
        'drivers/usb/dwc3/dwc3-qcom.c': qcom,
        'drivers/power/supply/qcom_battmgr.c': battmgr,
    }
    digest = hashlib.sha256(''.join(
        f'{hashlib.sha256(sources[k].encode()).hexdigest()}  {k}\n' for k in sorted(sources)
    ).encode()).hexdigest()
    print(f'sources_sha256={digest}')
    print('static: pre_set_role int contract, qcom role cache removed, probe override, IRQ restore present')


if __name__ == '__main__':
    try:
        main()
    except (AssertionError, subprocess.CalledProcessError) as exc:
        print(f'FAIL: {exc}', file=sys.stderr)
        sys.exit(1)
