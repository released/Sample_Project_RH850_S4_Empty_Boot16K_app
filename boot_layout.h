#ifndef S4_BOOT_LAYOUT_H
#define S4_BOOT_LAYOUT_H

/* Editable in each independent Boot/App project; keep the pair identical. */
#define BOOT_FLASH_SIZE             (0x00004000UL)
#define DEVICE_BOOT_IRQ_ENTRIES    (128U)
#define DEVICE_APP_IRQ_ENTRIES     (512U)
#define DEVICE_CODE_FLASH_SIZE     (0x00300000UL)
#define DEVICE_MAIN_OSC_MHZ         (16UL)
#define DEVICE_CPU_MHZ              (120UL)
#define DEVICE_APP_START            (BOOT_FLASH_SIZE)
#define DEVICE_APP_EBASE_OFFSET     (0x00000200UL)
#define DEVICE_APP_INTBP_OFFSET     (0x00000400UL)
#define DEVICE_APP_CODE_OFFSET      (0x00001000UL)
#define DEVICE_FLASH_PAGE_SIZE     (256U)
#define DEVICE_BOOT_HOLD_MS         (3000UL)

#endif
