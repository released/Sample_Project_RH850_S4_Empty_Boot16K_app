# RH850/F1KM-S4 無通訊介面 App：Boot16K

[工程入口](../README.md) · [English README](../README.en.md) · [HTML](PROJECT_GUIDE.html) · [PDF](PROJECT_GUIDE.pdf)

## 1. 使用範圍

- MCU：R7F7016463AFP，144-pin，3 MiB Code Flash。
- 工程：`Sample_Project_RH850_S4_Empty_Boot16K_app`。
- [配對工程](https://github.com/released/Sample_Project_RH850_S4_Empty_Boot16K/blob/main/README.md)擁有自己的來源、工程設定與輸出。
- 保留時脈、OSTM0、FCL／RAM reader 與 Boot/App 交接。
- 不包含通訊驅動、console、協定解析、固定映像格式或驗證演算法。
- Boot 的有效性回呼預設回傳 0，未實作時會留在 Boot。

```mermaid
flowchart TD
    accTitle: 無通訊介面的 Boot App 交接
    accDescr: Reset 初始化 RAM ECC，Boot 建立時脈與 timer。產品有效性與更新狀態同意後才進入 App。App 可透過本地 API 請求重置回 Boot，沒有通訊命令。
    A[Reset 與 RAM ECC] --> B[Boot 時脈與 OSTM0]
    B --> C{有效且未更新}
    C -->|否| D[留在 Boot 前景]
    C -->|是| E[設定 EBASE INTBP]
    E --> F[App startup 與前景]
    F --> G[本地 ReturnToBoot API]
    G --> A
```

- 本配置採 `CKDIVMD=1`：CPUCLK 120 MHz，CPUCLK_L 30 MHz，OSTM0 比較值 29999，標稱週期 1 ms。
- 配對 Boot、CS+ OPBT0 bit12 及 SC Clock 的 CKDIVMD 必須一致。重新產生後，在 CS+ Rebuild 核對 timer 設定。
- 分頻依據：RH850/F1KH、F1KM 硬體手冊 R01UH0684EJ0130，Table12AB.1 與 Table44.22。

## 2. CS+ 建置與下載

1. 在 CS+ for CC 開啟 `Sample_Project_RH850_S4_Empty_Boot16K_app.mtpj`。
2. 確認裝置為 `R7F701646`，使用 `DefaultBuild`。
3. 執行 Rebuild Project，確認編譯、連結與工程檢查完成。
4. 分別重建 Boot 與 App，核對分區一致。
5. Boot 下載 `DefaultBuild/*_program.mot`。
6. App 下載 `DefaultBuild/*_program.hex`，不改寫 Boot 區。
7. 從 Reset 啟動，不直接將 PC 設至 App main。

App 除錯下載設定：

1. 在 Download File Settings 保留 App `.abs` 的 Symbol download。
2. 取消該 `.abs` 的 Object download。
3. 新增當次 `*_program.hex`，選 Intel HEX，offset 為 0。
4. 保留 Boot，再下載 App 範圍。

`*_update.bin` 僅是從 App base 起算的 raw image，沒有可接收它的通訊協定。
使用自備 Host 前，須先實作介面及更新流程。

## 3. 分區、IRQ 與 RAM

| 項目 | 位址 / 大小 |
| --- | --- |
| Boot | `0x00000000–0x00003FFF` / 16 KiB |
| App entry | `0x00004000` |
| App EBASE / INTBP | `0x00004200` / `0x00004400` |
| App code | `0x00005000` |
| Boot IRQ / App IRQ | 128 / 512 entries |
| Boot table / code | `0x200` / `0x400` |
| 一般資料 / stack | `0xFEDD0000` 起，stack 2 KiB |
| RAM reader | `0xFEDF7000`，保留 4 KiB |
| FCL RAM | `0xFEDF8000`，保留 28 KiB |
| 共用 cookie | `0xFEDFFFF0`，16 bytes |

- Boot 僅啟用 OSTM0 channel 84，使用 128-entry IRQ table。
- App 保留 512-entry IRQ table，沒有通訊中斷綁定。
- 先遮蔽晶片已實作的 EI channel，再由 OSTM0 初始化啟用 timer。
- 新增 Boot IRQ 時，須同步路由、table 與檢查器，不可直接啟用超出 128 的 channel。
- RAM ECC 初始化從 `0xFEDD0000` 起，保留 cookie 的交接行為。
- 時脈選用 `src/smc_gen/general/r_cg_cgc.c`，維持 16 MHz / CPU120。
- `Device_TickIsr()` 計數與舉旗，`loop()` 在保留 IRQ 狀態的短臨界區取出旗標。
- 前景每次消費 1 秒旗標時累加獨立 `g_u32_counter`，不在 ISR 輸出資料。

## 4. FCL 使用順序

```mermaid
flowchart TD
    accTitle: 不含傳輸協定的 Flash 服務
    accDescr: 產品自行決定資料來源與有效性。Boot 提供 FCL 初始化、block 擦除與 page 寫入。失敗時保留 Boot，由產品決定復原，不自動重寫。
    A[產品自行提供資料與更新策略] --> B[FlashInit]
    B --> C[擦除允許的 App block]
    C --> D[寫入完整 page]
    D --> E[產品自訂驗證]
    E --> F{結果可接受}
    F -->|否| G[留在 Boot 產品決定復原]
    F -->|是| H[結束更新並交接 App]
```

1. 啟動完成 RAM ECC，前景初始化由 `Device_ReadPrepare()` 準備 reader。
2. 呼叫 `Device_FlashInit()`，依序完成 FCL Init、CopySections 與 PREPARE_ENV。
3. 確認實際 block 數、Flash 尾端及 Boot/App 擦除邊界。
4. 呼叫 `Device_FlashErase(byte_address)`，地址須位於 App 並對齊 block。
5. 呼叫 `Device_FlashWritePage(byte_address, page)`，每頁 256 bytes，buffer 須 4-byte 對齊。
6. 每次檢查結果，失敗時讀取 `Device_FlashLastStatus()`。
7. 使用 `Device_FlashRead()` 讀回所需內容。
8. 產品自行決定完整性、有效性與失敗復原。

- 前 64 KiB 是 8 KiB blocks，後續是 32 KiB blocks。
- 擦寫限 Boot 執行，App 不連結 FCL 擦寫驅動。
- P/E 操作期間 IRQ 遮蔽，不執行通訊或輸出 Log。
- 保留 internal-handler、RAM copy、Boot 保護與對齊檢查。
- 不提供更新引擎、封包格式或固定驗證欄位。

## 5. 有效性與返回 Boot

- `UserImage_ValidateApplication(void)` 由產品實作，預設為 0。
- Boot-only `UserImage_UpdateActive(void)` 在產品更新中應回傳非零。
- Boot 等待 3 秒後只嘗試一次自動交接，未通過有效性則維持 Boot。
- `Device_RunApplication()` 停止 timer，設定 EBASE／INTBP，寫入 App owner 後跳轉 startup。
- App 呼叫 `Device_ReturnToBoot()` 會記錄請求並重置，Boot 消費一次並留在 Boot。
- 一般 `RH850_software_reset()` 不建立停留 Boot 請求。
- 若自行加入通訊介面，須自行確認命令、完整回覆及介面停止條件，再呼叫本地交接 API。

## 6. 更改分區

| Boot | `BOOT_FLASH_SIZE` | App entry | EBASE | INTBP | App code |
| --- | --- | --- | --- | --- | --- |
| 16 KiB | `0x00004000UL` | `0x4000` | `0x4200` | `0x4400` | `0x5000` |
| 32 KiB | `0x00008000UL` | `0x8000` | `0x8200` | `0x8400` | `0x9000` |

1. 修改配對兩個 `boot_layout.h` 的 `BOOT_FLASH_SIZE`。
2. 在 App 的 Link Options → Section start address 同步 APP_ENTRY／RESET／EIINTTBL 與一般 ROM 群組。
3. Boot RESET／EIINTTBL／一般 ROM 起點維持 0／0x200／0x400。
4. 保留 RAM、FCL、reader 與必要連結根。
5. 分別在 CS+ Rebuild，核對 map、生成的交接位址及 image summary。
6. 重新產生 App BIN／HEX，不能混用不同分區輸出。

## 7. 占用與實板條件

- 當前 App 連結位址占用為 5,700 bytes。
- 本角色分區尾端剩餘 3,123,644 bytes。
- [README 占用分布](../README.md)另列 FCL、IRQ、啟動、平台、C runtime 與 RAM 配置。
- 實際占用來自當次 map／映像，不把 FCL RAM 保留區算進 ROM。
- 尚未代表實板 Flash、冷啟動、交接或時序已通過。

[RH850/F1KM-S4](https://www.renesas.com/en/products/rh850-f1km-s4) · [FCL](https://www.renesas.com/en/document/apn/rh850-code-flash-libraries)

Renesas SDK／FCL 保留原廠聲明與使用條件。
