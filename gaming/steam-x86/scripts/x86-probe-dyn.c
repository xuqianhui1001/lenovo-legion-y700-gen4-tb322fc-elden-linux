/* x86-probe-dyn.c — x86_64 动态 PIE 探针（box64 动态 ELF / x86_64 DSO 基线验收用）。
 * 依赖 x86-probe-lib.c 编出的 libx86probe.so（运行时从 /usr/lib/x86_probe 加载）。
 * 用法: probe-dyn-x86_64          → 输出 probe_rc=0，退出码 0
 *       probe-dyn-x86_64 --fail   → 输出 probe_rc=7，退出码 7（验证退出码透传）
 */
#define _GNU_SOURCE
#include <stdio.h>
#include <string.h>
#include <stdint.h>
#include <sys/utsname.h>

extern uint64_t probe_dso_value(void);

int main(int argc, char **argv)
{
    struct utsname u;
    uint64_t acc = 0;
    for (int i = 0; i < 64; i++)
        acc = acc * 131 + (uint64_t)i;
    memset(&u, 0, sizeof(u));
    if (uname(&u) != 0) {
        perror("uname");
        return 2;
    }
    printf("probe=x86_64-box64-dyn\n");
    printf("argv0=%s\n", argc > 0 ? argv[0] : "(none)");
    printf("argc=%d\n", argc);
    printf("uname.sysname=%s\n", u.sysname);
    printf("uname.machine=%s\n", u.machine);
    printf("pointer_bits=%zu\n", sizeof(void *) * 8);
    printf("dso=x86_64-shared\n");
    printf("dso_value=%llx\n", (unsigned long long)probe_dso_value());
    printf("checksum=%016llx\n", (unsigned long long)acc);
    if (argc > 1 && strcmp(argv[1], "--fail") == 0) {
        printf("probe_rc=7\n");
        return 7;
    }
    printf("probe_rc=0\n");
    return 0;
}
