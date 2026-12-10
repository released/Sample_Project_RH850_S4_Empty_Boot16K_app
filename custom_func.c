/*_____ I N C L U D E S ____________________________________________________*/
#include "r_smc_entry.h"
#include "custom_func.h"
#include "device_platform.h"
#include "device_irq.h"
#include "user_image.h"

/*_____ D E C L A R A T I O N S ____________________________________________*/
volatile unsigned long g_u32_counter;
static volatile unsigned long g_tick;
static volatile unsigned short g_timer_count;
static volatile unsigned char g_timer_1000ms;
#if defined(DEVICE_ROLE_APP)
volatile uint32_t g_cg_sync_read;
#else
static unsigned char g_stay_in_boot;
static unsigned char g_handoff_attempted;
#endif

/*_____ D E F I N I T I O N S ______________________________________________*/
/*_____ M A C R O S ________________________________________________________*/
/*_____ F U N C T I O N S __________________________________________________*/
unsigned long get_tick(void)
{
    return g_tick;
}

void Device_TickIsr(void)
{
    g_tick++;
    g_timer_count++;
    if (g_timer_count >= 1000U)
    {
        g_timer_count = 0U;
        g_timer_1000ms = 1U;
    }
}

void ostmr_1ms_IRQ(void)
{
    Device_TickIsr();
}

void tmr_1ms_IRQ(void)
{
}

void hardware_init(void)
{
    volatile unsigned long *cookie;
#if defined(DEVICE_ROLE_BOOT)
    unsigned long request;
#endif

    DI();
#if defined(DEVICE_ROLE_BOOT)
    Device_BootIrqMaskAll();
#endif
    cookie = (volatile unsigned long *)BOOT_APP_SHARED_RAM_ADDRESS;
#if defined(DEVICE_ROLE_BOOT)
    request = 0UL;
    if (cookie[0] == BOOT_APP_SIGNATURE && cookie[2] == ~cookie[1])
    {
        request = cookie[1];
    }
    g_stay_in_boot = (unsigned char)(request == BOOT_APP_ENTER_REQUEST);
    cookie[0] = BOOT_APP_SIGNATURE;
    cookie[1] = 0UL;
    cookie[2] = 0xFFFFFFFFUL;
    cookie[3] = BOOT_APP_OWNER_BOOT;
    RESCTL.RESFC = 0x00000200UL;
    __syncp();
    R_CGC_Create();
#else
    if (cookie[0] != BOOT_APP_SIGNATURE || cookie[1] != 0UL ||
        cookie[2] != 0xFFFFFFFFUL || cookie[3] != BOOT_APP_OWNER_APP)
    {
        RH850_software_reset();
    }
#endif
    R_Config_OSTM0_Create();
    if (!Device_ReadPrepare())
    {
        for (;;)
        {
            NOP();
        }
    }
    R_Config_OSTM0_Start();
    EI();
}

void loop(void)
{
    unsigned long psw;
    unsigned char elapsed;

    psw = Device_IrqSave();
    elapsed = g_timer_1000ms;
    g_timer_1000ms = 0U;
    Device_IrqRestore(psw);
    if (elapsed)
    {
        g_u32_counter++;
    }
#if defined(DEVICE_ROLE_BOOT)
    if (!g_stay_in_boot && !g_handoff_attempted && !UserImage_UpdateActive() &&
        get_tick() >= DEVICE_BOOT_HOLD_MS)
    {
        g_handoff_attempted = 1U;
        (void)Device_RunApplication();
    }
#endif
}

void R_Config_OSTM0_Create_UserInit(void)
{
}

void R_CGC_Create_UserInit(void)
{
}
