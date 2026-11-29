/*
 * sp_app_adapter.c -- spinel ESP32-C3 firmware adapter (M2)
 *
 * ESP-IDF's startup (components/esp_system/startup.c) never defines a
 * main(): the main task calls app_main(), then vTaskDelete(NULL). The
 * spinel-generated TU does define main(argc, argv) (it sets
 * _sp_main_argc/_sp_main_argv and calls sp_main_stack_run(_sp_main_body)),
 * so this adapter is a plain function call, not a POSIX handoff.
 *
 * On target the shim mmap is a MAP_FAILED stub, so sp_main_stack_run runs
 * the Ruby body in place -- on this task's stack (sized by
 * CONFIG_ESP_MAIN_TASK_STACK_SIZE, see sdkconfig.defaults).
 */

#include <stdio.h>
#include <stdlib.h>
#include "esp_log.h"
#include "esp_system.h"
#include "freertos/FreeRTOS.h"
#include "board.h"

/* Not including spinel_rt.h: it has non-inline definitions, and the
 * generated app.c (same component) already compiles them once. Just
 * declare what we call. */
int main(int argc, char **argv);
void sp_alloc_floors_from_env(void);   /* lib/sp_alloc.c */

void app_main(void)
{
    /* board first: on PMIC-held boards (M5StickS3) this keeps the power on */
    int brc = board_init();
    ESP_LOGI("spinel", "board: %s (init %d)", board_name(), brc);
    /* The main task's core comes from CONFIG_ESP_MAIN_TASK_AFFINITY:
       core 0 by default; core 1 for apps whose sdkconfig override moves
       it (app/wifi_status_dualcore.sdkconfig.esp32). */
    ESP_LOGI("spinel", "spinel app_main: calling generated main() on core %d",
             xPortGetCoreID());
    /* GC trigger: spinel's default first-collection threshold is 256 KB,
       sized for hosts. A C3 has ~250 KB of heap free here, so allocating
       programs ran out of memory before the first collection. Seed the
       threshold from the free heap (a quarter of it, 16..256 KB) unless the
       environment already says otherwise. The RT reads the variable in a
       constructor (before app_main), so re-run its reader after setenv. */
    {
        size_t kb = esp_get_free_heap_size() / 4 / 1024;
        if (kb < 16) kb = 16;
        if (kb > 256) kb = 256;
        char v[12];
        snprintf(v, sizeof v, "%u", (unsigned)kb);
        setenv("SPINEL_GC_THRESHOLD_KB", v, 0);
        sp_alloc_floors_from_env();
        ESP_LOGI("spinel", "GC threshold %s KB (free heap %u)",
                 getenv("SPINEL_GC_THRESHOLD_KB"), (unsigned)esp_get_free_heap_size());
    }
    /* argc=0/argv=NULL: no ARGV on target; spinel's TU only stashes them. */
    int rc = main(0, NULL);
    ESP_LOGI("spinel", "spinel app: main() returned %d", rc);
    /* startup.c's main task vTaskDelete(NULL)s right after we return. */
}