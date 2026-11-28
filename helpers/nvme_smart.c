/*
 * nvme_smart.c — print the lifetime SMART/Health log of an NVMe disk.
 * Read-only: it only asks for the SMART log; it never sends any other command.
 * Uses the public IOKit header storage/nvme/NVMeSMARTLibExternal.h, the same
 * path smartmontools takes on macOS. No root needed for the internal disk.
 *
 *   nvme_smart [bsd name]        default disk0
 *
 * Output, one "key=value" per line, values in decimal:
 *   critical_warning temperature_k spare spare_threshold percent_used
 *   data_units_read data_units_written power_cycles power_on_hours
 *   unsafe_shutdowns media_errors error_log_entries
 * A data unit is 1000 × 512 bytes. Exit status: 0 ok, 2 bad argument,
 * 3 no such disk, 4 not an NVMe disk with SMART, 5 plug-in failed, 6 read failed,
 * 7 a counter beyond 64 bits (never seen on a real disk).
 *
 * Build: clang -arch arm64 -arch x86_64 -mmacosx-version-min=10.15 -O2 \
 *          -framework IOKit -framework CoreFoundation nvme_smart.c -o nvme_smart
 */
#include <stdio.h>
#include <string.h>
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <IOKit/IOCFPlugIn.h>
#include <IOKit/storage/nvme/NVMeSMARTLibExternal.h>

static int valid_name(const char *s)
{
    size_t n = strlen(s);
    if (n == 0 || n > 31) return 0;
    for (; *s; s++)
        if (!((*s >= 'a' && *s <= 'z') || (*s >= '0' && *s <= '9'))) return 0;
    return 1;
}

int main(int argc, char **argv)
{
    const char *bsd = argc > 1 ? argv[1] : "disk0";
    io_service_t svc, parent;
    IOCFPlugInInterface **plugin = NULL;
    IONVMeSMARTInterface **smart = NULL;
    NVMeSMARTData d;
    SInt32 score = 0;
    CFTypeRef cap;
    IOReturn kr;

    if (!valid_name(bsd)) return 2;
    /* MACH_PORT_NULL is the default main port on every release (kIOMainPortDefault is 12+). */
    svc = IOServiceGetMatchingService(MACH_PORT_NULL, IOBSDNameMatching(MACH_PORT_NULL, 0, bsd));
    if (!svc) return 3;

    /* Walk up to the node that says it can do NVMe SMART. */
    for (;;) {
        cap = IORegistryEntryCreateCFProperty(svc, CFSTR("NVMe SMART Capable"), kCFAllocatorDefault, 0);
        if (cap) { CFRelease(cap); break; }
        if (IORegistryEntryGetParentEntry(svc, kIOServicePlane, &parent) != KERN_SUCCESS) {
            IOObjectRelease(svc);
            return 4;
        }
        IOObjectRelease(svc);
        svc = parent;
    }

    kr = IOCreatePlugInInterfaceForService(svc, kIONVMeSMARTUserClientTypeID,
                                           kIOCFPlugInInterfaceID, &plugin, &score);
    IOObjectRelease(svc);
    if (kr != kIOReturnSuccess || !plugin) return 5;
    if ((*plugin)->QueryInterface(plugin, CFUUIDGetUUIDBytes(kIONVMeSMARTInterfaceID),
                                  (LPVOID *)&smart) != S_OK || !smart) {
        IODestroyPlugInInterface(plugin);
        return 5;
    }

    memset(&d, 0, sizeof d);
    kr = (*smart)->SMARTReadData(smart, &d);
    (*smart)->Release(smart);
    IODestroyPlugInInterface(plugin);
    if (kr != kIOReturnSuccess) return 6;

    /* 128-bit counters: the high half is 0 for any real disk; print the low half. */
    if (d.DATA_UNITS_READ[1] || d.DATA_UNITS_WRITTEN[1] || d.POWER_CYCLES[1] ||
        d.POWER_ON_HOURS[1] || d.UNSAFE_SHUTDOWNS[1] || d.MEDIA_ERRORS[1] ||
        d.NUM_ERROR_INFO_LOG_ENTRIES[1])
        return 7;
    printf("critical_warning=%u\n", d.CRITICAL_WARNING);
    printf("temperature_k=%u\n", d.TEMPERATURE);
    printf("spare=%u\n", d.AVAILABLE_SPARE);
    printf("spare_threshold=%u\n", d.AVAILABLE_SPARE_THRESHOLD);
    printf("percent_used=%u\n", d.PERCENTAGE_USED);
    printf("data_units_read=%llu\n", (unsigned long long)d.DATA_UNITS_READ[0]);
    printf("data_units_written=%llu\n", (unsigned long long)d.DATA_UNITS_WRITTEN[0]);
    printf("power_cycles=%llu\n", (unsigned long long)d.POWER_CYCLES[0]);
    printf("power_on_hours=%llu\n", (unsigned long long)d.POWER_ON_HOURS[0]);
    printf("unsafe_shutdowns=%llu\n", (unsigned long long)d.UNSAFE_SHUTDOWNS[0]);
    printf("media_errors=%llu\n", (unsigned long long)d.MEDIA_ERRORS[0]);
    printf("error_log_entries=%llu\n", (unsigned long long)d.NUM_ERROR_INFO_LOG_ENTRIES[0]);
    return 0;
}
