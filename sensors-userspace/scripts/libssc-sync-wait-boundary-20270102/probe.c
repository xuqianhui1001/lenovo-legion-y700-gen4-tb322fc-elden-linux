// Host-only boundary probe for ssc_common_wait_sync_context().
// Exercises real libssc-common.c code; no sensor, QRTR or device involved.
#include <time.h>
#include "libssc-common-private.h"

static GPollFunc original_poll;
static guint polls, immediate;
static gboolean nested_event;

static gint count_poll(GPollFD *fds, guint n, gint ms)
{
    polls++;
    immediate += ms == 0;
    return original_poll(fds, n, ms);
}

static gboolean reply(gpointer data)
{
    g_task_return_boolean(G_TASK(data), TRUE);
    return G_SOURCE_REMOVE;
}

static gboolean early_reply(gpointer data)
{
    g_task_return_boolean(G_TASK(data), TRUE);
    return G_SOURCE_REMOVE;
}

static gint64 cpu_us(void)
{
    struct timespec t;
    g_assert_cmpint(clock_gettime(CLOCK_THREAD_CPUTIME_ID, &t), ==, 0);
    return (gint64)t.tv_sec * G_USEC_PER_SEC + t.tv_nsec / 1000;
}

static gint64 wait_task(GTask *task, SyncContext *ctx)
{
    gint64 start = g_get_monotonic_time();
    ssc_common_wait_sync_context(ctx);
    gint64 elapsed = g_get_monotonic_time() - start;
    g_assert_true(ctx->finished);
    g_assert_true(G_TASK(ctx->result) == task);
    g_assert_true(g_task_propagate_boolean(task, NULL));
    return elapsed;
}

static gpointer complete_from_thread(gpointer data)
{
    g_usleep(250 * 1000);
    g_task_return_boolean(G_TASK(data), TRUE);
    return NULL;
}

static void run_delayed(void)
{
    SyncContext ctx = {0};
    ssc_common_init_sync_context(&ctx);
    GTask *task = g_task_new(NULL, NULL, ssc_common_callback_sync_context, &ctx);
    g_timeout_add(250, reply, task);
    gint64 cpu = cpu_us();
    gint64 elapsed = wait_task(task, &ctx);
    cpu = cpu_us() - cpu;
    g_print("wall_us=%" G_GINT64_FORMAT " thread_cpu_us=%" G_GINT64_FORMAT
            " glib_polls=%u timeout_zero=%u reply=ok\n", elapsed, cpu, polls, immediate);
    ssc_common_clear_sync_context(&ctx);
    g_object_unref(task);
}

static void run_thread(void)
{
    SyncContext ctx = {0};
    ssc_common_init_sync_context(&ctx);
    GTask *task = g_task_new(NULL, NULL, ssc_common_callback_sync_context, &ctx);
    GThread *thread = g_thread_new("completer", complete_from_thread, task);
    gint64 cpu = cpu_us();
    gint64 elapsed = wait_task(task, &ctx);
    cpu = cpu_us() - cpu;
    g_thread_join(thread);
    g_print("wall_us=%" G_GINT64_FORMAT " thread_cpu_us=%" G_GINT64_FORMAT
            " glib_polls=%u timeout_zero=%u reply=ok\n", elapsed, cpu, polls, immediate);
    ssc_common_clear_sync_context(&ctx);
    g_object_unref(task);
}

static void run_early(void)
{
    SyncContext ctx = {0};
    ssc_common_init_sync_context(&ctx);
    GTask *task = g_task_new(NULL, NULL, ssc_common_callback_sync_context, &ctx);
    g_idle_add(early_reply, task);
    gint64 cpu = cpu_us();
    gint64 elapsed = wait_task(task, &ctx);
    cpu = cpu_us() - cpu;
    g_print("wall_us=%" G_GINT64_FORMAT " thread_cpu_us=%" G_GINT64_FORMAT
            " glib_polls=%u timeout_zero=%u reply=ok\n", elapsed, cpu, polls, immediate);
    ssc_common_clear_sync_context(&ctx);
    g_object_unref(task);
}

static gboolean outer_marker(gpointer data)
{
    nested_event = TRUE;
    return G_SOURCE_REMOVE;
}

static gboolean nested_start(gpointer data)
{
    GMainLoop *loop = data;
    SyncContext ctx = {0};
    ssc_common_init_sync_context(&ctx);
    GTask *task = g_task_new(NULL, NULL, ssc_common_callback_sync_context, &ctx);
    nested_event = FALSE;
    polls = immediate = 0;
    g_timeout_add(250, reply, task);
    g_timeout_add(50, outer_marker, NULL);
    gint64 cpu = cpu_us();
    gint64 elapsed = wait_task(task, &ctx);
    cpu = cpu_us() - cpu;
    g_print("wall_us=%" G_GINT64_FORMAT " thread_cpu_us=%" G_GINT64_FORMAT
            " glib_polls=%u timeout_zero=%u reply=ok nested_event=%s\n",
            elapsed, cpu, polls, immediate, nested_event ? "yes" : "no");
    ssc_common_clear_sync_context(&ctx);
    g_object_unref(task);
    g_main_loop_quit(loop);
    return G_SOURCE_REMOVE;
}

static void run_nested(void)
{
    GMainLoop *loop = g_main_loop_new(NULL, FALSE);
    g_timeout_add(10, nested_start, loop);
    g_main_loop_run(loop);
    g_main_loop_unref(loop);
}

static gpointer hold_context(gpointer data)
{
    GMainContext *main_ctx = g_main_context_default();
    gboolean acquired = g_main_context_acquire(main_ctx);
    /* communicate result via atomic int */
    g_atomic_int_set((gint *)data, acquired ? 1 : -1);
    g_usleep(150 * 1000);
    if (acquired)
        g_main_context_release(main_ctx);
    return NULL;
}

static void run_occupied(void)
{
    gint acquired = 0;
    GThread *thread = g_thread_new("holder", hold_context, &acquired);
    /* spin briefly until holder reports acquisition */
    for (int i = 0; i < 1000 && g_atomic_int_get(&acquired) == 0; i++)
        g_usleep(1000);
    g_assert_cmpint(g_atomic_int_get(&acquired), ==, 1);

    SyncContext ctx = {0};
    ssc_common_init_sync_context(&ctx);
    GTask *task = g_task_new(NULL, NULL, ssc_common_callback_sync_context, &ctx);
    g_timeout_add(250, reply, task);
    gint64 cpu = cpu_us();
    gint64 elapsed = wait_task(task, &ctx);
    cpu = cpu_us() - cpu;
    g_thread_join(thread);
    g_print("wall_us=%" G_GINT64_FORMAT " thread_cpu_us=%" G_GINT64_FORMAT
            " glib_polls=%u timeout_zero=%u reply=ok held_ms=150\n",
            elapsed, cpu, polls, immediate);
    ssc_common_clear_sync_context(&ctx);
    g_object_unref(task);
}

int main(int argc, char **argv)
{
    const char *mode = argc > 1 ? argv[1] : "delayed";
    GMainContext *main_ctx = g_main_context_default();
    original_poll = g_main_context_get_poll_func(main_ctx);
    g_main_context_set_poll_func(main_ctx, count_poll);
    if (g_str_equal(mode, "delayed"))
        run_delayed();
    else if (g_str_equal(mode, "thread"))
        run_thread();
    else if (g_str_equal(mode, "early"))
        run_early();
    else if (g_str_equal(mode, "nested"))
        run_nested();
    else if (g_str_equal(mode, "occupied"))
        run_occupied();
    else
        g_error("unknown mode %s", mode);
    g_main_context_set_poll_func(main_ctx, original_poll);
    return 0;
}
