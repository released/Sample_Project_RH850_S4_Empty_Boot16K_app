# RH850/F1KM-S4 Empty App — Boot16K

[繁體中文](README.md) | [English](README.en.md)

Independent CS+ project `Sample_Project_RH850_S4_Empty_Boot16K_app` for R7F7016463AFP, 144 pins, 3 MiB Code Flash.
The external crystal is 16 MHz, CPU clock is 120 MHz, and the paired Boot reserves 16 KiB.

- No I2C, UART, CAN, Xmodem, console or packet protocol is linked or initialized.
- The clock, 1 ms OSTM0 timer, RAM/ECC startup, Flash services and Boot/App handoff remain.
- No fixed image header, Metadata, CRC algorithm or update engine is supplied.
- Product validity belongs to `UserImage_ValidateApplication(void)`, which returns 0 by default.
- Boot-only `UserImage_UpdateActive(void)` is also empty. An active product update must block handoff.
- ISP Tool and a Host bridge are not dependencies.

- Timebase: with CPUCLK 120 MHz and `CKDIVMD=1`, OSTM0 uses CPUCLK_L 30 MHz; `CMP=29999` gives a nominal 1 ms period.
- The paired Boot clock, CS+ OPBT0 bit12 and Smart Configurator CKDIVMD selection must agree.
- After Smart Configurator generation, use CS+ Rebuild and confirm OSTM0 compare 29999.

## First use in CS+

1. Open `Sample_Project_RH850_S4_Empty_Boot16K_app.mtpj` in CS+ for CC.
2. Confirm target `R7F701646` and mode `DefaultBuild`.
3. Select Rebuild Project and check the full compile/link and pre/post-build output.
4. Rebuild the [independent paired project](https://github.com/released/Sample_Project_RH850_S4_Empty_Boot16K/blob/main/README.en.md) separately.
5. Program Boot from `*_program.mot` and App from `*_program.hex`.
6. Start from Reset through Boot. Default validity rejects App handoff until the product policy is implemented.
7. Inspect `g_u32_counter` in the CS+ Watch window. No serial terminal or LED is required.

[Detailed guide in Traditional Chinese](docs/PROJECT_GUIDE.md) · [HTML](docs/PROJECT_GUIDE.html) · [PDF](docs/PROJECT_GUIDE.pdf)

## Source entry points

| File | Responsibility |
| --- | --- |
| `custom_func.c/.h` | `hardware_init()`, foreground `loop()` and ISR-count/foreground-flag timer service |
| `boot_layout.h` | Boot partition, Flash capacity, clock and IRQ contracts |
| `hal/image/user_image.c/.h` | Empty product validity and Boot update-active hooks |
| `hal/flash/device_flash.c` | Boot-only FCL initialization, erase, page write and status |
| `hal/flash/flash_geometry.c` | Mixed block geometry, page alignment and Boot protection |
| `hal/device/device_read.c` | ECC-safe Flash reading through the local RAM reader |
| `hal/device/device_handoff.c` | Local App-to-Boot reset and Boot-to-App handoff APIs |
| `src/smc_gen/general/r_cg_cgc.c` | Selected clock implementation |
| `.scfg`, `generated_projection` | Clock/timer configuration and owned IRQ/startup projection |

## Partition and integration

| Item | Address / size |
| --- | --- |
| Boot | `0x00000000–0x00003FFF` / 16 KiB |
| App entry | `0x00004000` |
| App EBASE / INTBP | `0x00004200` / `0x00004400` |
| App code | `0x00005000` |
| Boot IRQ / App IRQ | 128 / 512 entries |

- Boot has a 128-entry table at `0x200`; general code starts at `0x400`. OSTM0 uses channel 84.
- App retains its full 512-entry table and uses the selected partition's entry/EBASE/INTBP.
- The first 64 KiB uses 8 KiB erase blocks; subsequent blocks are 32 KiB. Page writes use 256 bytes.
- Boot Flash APIs reject Boot addresses, invalid alignment and out-of-range requests.
- App does not link the FCL erase/program driver.
- `Device_ReturnToBoot()` is a local API. It stores the shared-RAM request and resets; no communication command is installed.
- `Device_RunApplication()` additionally requires product-approved validity and no active update.
- Adding a product interface requires its own source, configuration, IRQ routing and completion policy. The hooks do not implement a protocol.
- Build size, RAM allocation and component percentages are listed below from the actual linked image.

## Hardware and compatibility

- This project uses the existing F1KM-S4 R7F7016463AFP/16 MHz board configuration and assigns no communication or LED pins.
- Preserve RAM initialization from `0xFEDD0000`, linked data at `0xFEDD0000`, RAM reader at `0xFEDF7000`, FCL RAM at `0xFEDF8000` and the 16-byte cookie at `0xFEDFFFF0`.
- Boot and App must use the same partition. Do not mix the I2C project configuration with this no-interface configuration.
- The project-local FCL Type T01 V2.13 and original Renesas notices are retained.
- Flash P/E execution runs from copied RAM code with interrupts masked. The timer tick is not elapsed wall time while Flash blocks interrupts.
- Physical Flash, startup, reset, handoff and timing still require matching board validation.

[RH850/F1KM-S4](https://www.renesas.com/en/products/rh850-f1km-s4) · [FCL](https://www.renesas.com/en/document/apn/rh850-code-flash-libraries)

<!-- CODE-SIZE:BEGIN -->
## Linked size and allocation

These values describe this example in DefaultBuild. After project changes, the current map is authoritative.

| Item | Bytes |
| --- | ---: |
| Paired Boot reservation | 16,384 |
| This role’s Flash partition | 3,129,344 |
| Linked PROGRAM + ROMDATA | 4,162 |
| Occupied address span, including gaps | 5,700 |
| Remaining contiguous partition space | 3,123,644 |

Partition utilization: **0.18%**.

| Component | Flash bytes | % of occupied span |
| --- | ---: | ---: |
| FCL ROM sections (R_FCL_*) | 0 | 0.00% |
| IRQ table | 2,048 | 35.93% |
| Reset, startup and initialization tables | 838 | 14.70% |
| Flash API, geometry and FCL support | 0 | 0.00% |
| Flash read and ECC-safe reader | 282 | 4.95% |
| ISR wrappers and IRQ masks | 196 | 3.44% |
| Clock, timer, CPU and Boot/App handoff | 354 | 6.21% |
| I2C/UART drivers and protocol hooks | 0 | 0.00% |
| printf/retarget | 0 | 0.00% |
| C runtime/compiler support | 176 | 3.09% |
| Foreground flow and user policy hooks | 256 | 4.49% |
| Other linked content/inter-object alignment | 12 | 0.21% |
| Section gaps without stored data | 1,538 | 26.98% |
| Total | 5,700 | 100.00% |

- Percentages use the occupied address span as denominator. Stored bytes and section gaps are accounted once.
- The FCL row sums R_FCL_* ROM sections. Flash API wrappers are separate.
- Zero indicates that the component is not linked. App does not link FCL erase/program code.
- FCL RAM buffers are not ROM code size. Rounded percentage totals may differ slightly from 100%.

### RAM allocation, separate from ROM

| Section | RAM bytes | % of linked RAM |
| --- | ---: | ---: |
| `.bss` | 17 | 0.28% |
| `.stack.bss` | 2,048 | 33.24% |
| `READ_RAM.bss` | 4,096 | 66.48% |
| Linker RAMDATA total | 6,161 | 100.00% |

The shared 16-byte handoff cookie is an additional fixed reservation outside this linker RAMDATA total.

[Size data](docs/data/code_size.json)
<!-- CODE-SIZE:END -->
