/* x86-probe-lib.c — x86_64 共享库夹具（被 x86-probe-dyn.c 动态链接；box64 应走 emulated DSO 路径）。
 * 编译：gcc -O2 -s -fPIC -shared x86-probe-lib.c -o libx86probe.so
 */
#include <stdint.h>

uint64_t probe_dso_value(void)
{
    return 0x5a5a1234ULL;
}
