# RH850/F1KM-S4 無通訊介面 App — Boot16K

[繁體中文](README.md) | [English](README.en.md)

獨立 CS+ 工程 `Sample_Project_RH850_S4_Empty_Boot16K_app`，目標為 R7F7016463AFP、144-pin、3 MiB Code Flash。
外部晶體為 16 MHz，CPU 為 120 MHz，配對 Boot 保留 16 KiB。

- 不連結或初始化 I2C、UART、CAN、Xmodem、console 或封包協定。
- 保留時脈、1 ms OSTM0 timer、RAM/ECC 啟動、Flash 服務及 Boot/App 交接。
- 不提供固定映像標頭、Metadata、CRC 演算法或更新引擎。
- `UserImage_ValidateApplication(void)` 保留空白，預設回傳 0。
- 僅 Boot 使用的 `UserImage_UpdateActive(void)` 也保留空白，產品更新中應阻擋交接。
- 不依賴 ISP Tool 或 Host bridge。

- 時基：CPUCLK 為 120 MHz、`CKDIVMD=1` 時，OSTM0 使用 CPUCLK_L 30 MHz；`CMP=29999` 對應標稱 1 ms。
- 配對 Boot 時脈、CS+ 的 OPBT0 bit12 與 Smart Configurator 的 CKDIVMD 設定須一致。
- Smart Configurator 重新產生後，在 CS+ 執行 Rebuild，核對 OSTM0 比較值為 29999。

## 在 CS+ 首次使用

1. 在 CS+ for CC 開啟 `Sample_Project_RH850_S4_Empty_Boot16K_app.mtpj`。
2. 確認裝置 `R7F701646`，模式為 `DefaultBuild`。
3. 選擇 Rebuild Project，檢查完整編譯、連結及 pre/post-build 輸出。
4. 另外重建[獨立配對工程](https://github.com/released/Sample_Project_RH850_S4_Empty_Boot16K/blob/main/README.md)。
5. Boot 使用 `*_program.mot`，App 使用 `*_program.hex` 燒錄。
6. 從 Reset 經 Boot 啟動。有效性未實作前，預設不交接 App。
7. 可在 CS+ Watch 觀察 `g_u32_counter`，不需要串列終端或 LED。

[詳細指南](docs/PROJECT_GUIDE.md) · [HTML](docs/PROJECT_GUIDE.html) · [PDF](docs/PROJECT_GUIDE.pdf)

## 程式入口

| 檔案 | 責任 |
| --- | --- |
| `custom_func.c/.h` | `hardware_init()`、前景 `loop()` 及 ISR 計數／前景舉旗服務 |
| `boot_layout.h` | Boot 分區、Flash 容量、時脈及 IRQ 契約 |
| `hal/image/user_image.c/.h` | 空白的產品有效性及 Boot 更新中回呼 |
| `hal/flash/device_flash.c` | 僅 Boot 使用的 FCL 初始化、擦除、page 寫入與狀態 |
| `hal/flash/flash_geometry.c` | 混合 block、page 對齊及 Boot 保護 |
| `hal/device/device_read.c` | 透過 RAM reader 進行 ECC-safe Flash 讀取 |
| `hal/device/device_handoff.c` | 本地 App 返回 Boot 及 Boot 交接 App 的 API |
| `src/smc_gen/general/r_cg_cgc.c` | 實際選用的時脈實作 |
| `.scfg`、`generated_projection` | Clock/timer 設定及工程擁有的 IRQ／啟動投影 |

## 分區與整合

| 項目 | 位址 / 大小 |
| --- | --- |
| Boot | `0x00000000–0x00003FFF` / 16 KiB |
| App entry | `0x00004000` |
| App EBASE / INTBP | `0x00004200` / `0x00004400` |
| App code | `0x00005000` |
| Boot IRQ / App IRQ | 128 / 512 entries |

- Boot 的 128-entry table 位於 `0x200`，一般程式起點為 `0x400`，OSTM0 使用 channel 84。
- App 保留完整 512-entry table，entry／EBASE／INTBP 對應所選分區。
- 前 64 KiB 採 8 KiB 擦除 block，後續採 32 KiB。每個寫入 page 為 256 bytes。
- Boot Flash API 拒絕 Boot 位址、未對齊及超出範圍的擦寫。
- App 不連結 FCL 擦寫驅動。
- `Device_ReturnToBoot()` 是本地 API，寫入共用 RAM 請求後重置，沒有內建通訊命令。
- `Device_RunApplication()` 還需要產品有效性同意及沒有活動更新。
- 加入產品介面時，須自行加入來源、設定、IRQ 路由及完成條件。空白回呼不等於已實作協定。
- 當次映像的建置大小、RAM 配置及各項占比列於下方。

## 硬體與相容性

- 沿用既有 F1KM-S4 R7F7016463AFP/16 MHz 板級配置，不指定通訊或 LED 腳位。
- 保留自 `0xFEDD0000` 起的 RAM 初始化、`0xFEDD0000` 一般資料、`0xFEDF7000` reader、`0xFEDF8000` FCL RAM 及 `0xFEDFFFF0` 的 16-byte cookie。
- Boot 與 App 必須採相同分區，且不能混用 I2C 工程的設定。
- 保留工程本地 FCL Type T01 V2.13 及 Renesas 原廠聲明。
- Flash P/E 由複製至 RAM 的程式執行，期間遮蔽中斷。此時 timer tick 不代表實際經過時間。
- 實體 Flash、啟動、重置、交接及時序仍須以對應實板確認。

[RH850/F1KM-S4](https://www.renesas.com/en/products/rh850-f1km-s4) · [FCL](https://www.renesas.com/en/document/apn/rh850-code-flash-libraries)

<!-- CODE-SIZE:BEGIN -->
## 程式占用與分布

數值對應本範例的 DefaultBuild。修改專案後，以當次 map 為準。

| 項目 | Bytes |
| --- | ---: |
| 配對 Boot 保留區 | 16,384 |
| 本角色可用 Flash 分區 | 3,129,344 |
| 連結 PROGRAM + ROMDATA | 4,162 |
| 連結位址占用，包含空隙 | 5,700 |
| 分區尾端剩餘連續空間 | 3,123,644 |

分區使用率：**0.18%**。

| 項目 | Flash bytes | 占目前位址占用 |
| --- | ---: | ---: |
| FCL ROM 段（R_FCL_*） | 0 | 0.00% |
| IRQ table | 2,048 | 35.93% |
| Reset、啟動與初始化表 | 838 | 14.70% |
| Flash API、geometry 與 FCL 支援 | 0 | 0.00% |
| Flash 讀取與 ECC-safe reader | 282 | 4.95% |
| ISR 包裝與 IRQ mask | 196 | 3.44% |
| 時脈、timer、CPU 與 Boot/App 交接 | 354 | 6.21% |
| I2C／UART 驅動與協定入口 | 0 | 0.00% |
| printf／retarget | 0 | 0.00% |
| C runtime／編譯器輔助 | 176 | 3.09% |
| 前景流程與自訂策略回呼 | 256 | 4.49% |
| 其他連結內容／物件間對齊 | 12 | 0.21% |
| 未存放資料的段間空隙 | 1,538 | 26.98% |
| 合計 | 5,700 | 100.00% |

- 比例以連結位址占用為分母，程式資料與段間空隙各計一次。
- FCL 列加總 R_FCL_* ROM 段，Flash API 包裝層另列。
- 0 表示未連結該項目，App 不連結 FCL 擦寫程式。
- FCL 的 RAM buffer 不算入 ROM code size。各項百分比四捨五入後，加總可能略異於 100%。

### RAM 配置，與 ROM 分開

| Section | RAM bytes | 占連結 RAM |
| --- | ---: | ---: |
| `.bss` | 17 | 0.28% |
| `.stack.bss` | 2,048 | 33.24% |
| `READ_RAM.bss` | 4,096 | 66.48% |
| Linker RAMDATA 合計 | 6,161 | 100.00% |

共用的 16-byte 交接 cookie 另行固定保留，未包含在此 Linker RAMDATA 合計。

[占用資料](docs/data/code_size.json)
<!-- CODE-SIZE:END -->
