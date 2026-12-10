#ifndef S4_EMPTY_CUSTOM_FUNC_H
#define S4_EMPTY_CUSTOM_FUNC_H
#include "r_cg_macrodriver.h"
void hardware_init(void);
void loop(void);
void ostmr_1ms_IRQ(void);
void tmr_1ms_IRQ(void);
extern volatile unsigned long g_u32_counter;
#endif
