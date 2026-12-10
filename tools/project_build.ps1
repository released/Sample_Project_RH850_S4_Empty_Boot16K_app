param([ValidateSet('pre','post')][string]$Action='pre')
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$name=Split-Path -Leaf $root
$app=$name.EndsWith('_app')
$utf8=New-Object Text.UTF8Encoding($false)
$header=[IO.File]::ReadAllText((Join-Path $root 'boot_layout.h'))
function Value([string]$key) {
    $m=[regex]::Match($header,'(?m)^#define\s+'+$key+'\s+\((0x[0-9A-Fa-f]+|[0-9]+)(?:UL|U|L)?\)\s*$')
    if(!$m.Success) {throw ('Expected one literal setting: '+$key)}
    if($m.Groups[1].Value.StartsWith('0x')) {return [Convert]::ToUInt32($m.Groups[1].Value.Substring(2),16)}
    return [uint32]$m.Groups[1].Value
}
function Write-Derived([string]$path,[string]$text) {
    if(!(Test-Path -LiteralPath $path) -or [IO.File]::ReadAllText($path) -cne $text) {[IO.File]::WriteAllText($path,$text,$utf8)}
}
$boot=Value BOOT_FLASH_SIZE
$flash=Value DEVICE_CODE_FLASH_SIZE
$count=if($app){Value DEVICE_APP_IRQ_ENTRIES}else{Value DEVICE_BOOT_IRQ_ENTRIES}
if((Value DEVICE_BOOT_IRQ_ENTRIES) -ne 128 -or (Value DEVICE_APP_IRQ_ENTRIES) -ne 512){throw 'Selected Boot/App IRQ table contract requires128/512 entries.'}
if($boot -notin @(0x4000,0x8000,0x10000,0x20000) -or $flash -ne 0x300000) {throw 'Unsupported S4 Boot partition or Code Flash geometry.'}
foreach($setting in @{DEVICE_APP_EBASE_OFFSET=0x200;DEVICE_APP_INTBP_OFFSET=0x400;DEVICE_APP_CODE_OFFSET=0x1000;DEVICE_FLASH_PAGE_SIZE=256}.GetEnumerator()) {
    if((Value $setting.Key) -ne $setting.Value) {throw ('Changing '+$setting.Key+' requires a coordinated image/startup contract change.')}
}
if((Value DEVICE_MAIN_OSC_MHZ) -ne 16 -or (Value DEVICE_CPU_MHZ) -ne 120) {throw 'Clock changes require matching SC generation and FCL review.'}
if($Action -eq 'pre') {
    [xml]$project=[IO.File]::ReadAllText((Join-Path $root ($name+'.mtpj')))
    [xml]$sc=[IO.File]::ReadAllText((Join-Path $root ($name+'.scfg')))
    foreach($includes in $project.SelectNodes('//COptionI-0')) {
        foreach($path in ($includes.InnerText -split '\r?\n')) {
            if(!(Test-Path -LiteralPath (Join-Path $root $path) -PathType Container)) {throw ('Missing project include directory: '+$path)}
        }
    }

    if($sc.smc.general.platform.id -cne 'R7F701646') {throw 'SC target must be R7F701646.'}
    foreach($device in $project.SelectNodes('//DeviceName')) {if($device.InnerText -cne 'R7F701646') {throw 'CS+ contains a mismatched device selection.'}}
    foreach($component in $sc.SelectNodes('//configuration[@name]')) {
        if($component.name -notin @('Config_OSTM0')) {throw 'No-interface project contains an unexpected SC component.'}
    }
    if($sc.SelectSingleNode('//tool[@id="Clock"]/option[@id="main_frequency"]').selection -cne 'main_frequency_16') {throw 'SC requires the selected 16MHz crystal.'}
    $clock=[IO.File]::ReadAllText((Join-Path $root 'src/smc_gen/general/r_cg_cgc.c'))
    $clockH=[IO.File]::ReadAllText((Join-Path $root 'src/smc_gen/general/r_cg_cgc.h'))
    if($clock -notmatch '_CGC_MAINOSC_16MHZ' -or $clock -notmatch '_CGC_CPU_CLK_SOURCE_CPLL1OUT' -or
       $clock -notmatch '_CGC_CPLLOUT_DIVIDER_4' -or $clockH -notmatch '_CGC_PLL1_DIVISION_RATIO\s+\(0x0000083BUL\)') {throw 'Generated CPU120 clock contract changed.'}
    $timer=[IO.File]::ReadAllText((Join-Path $root 'src/smc_gen/Config_OSTM0/Config_OSTM0.h'))
    if($timer -notmatch '_OSTM0_COMPARING_COUNTER\s+\(0x0000752FUL\)') {throw 'OSTM0 must retain the30000-clock1ms tick.'}
    $start=if($app){'APP_ENTRY/{0:X8},RESET/{1:X8},EIINTTBL.const/{2:X8},.const,.INIT_DSEC.const,.INIT_BSEC.const,.text,.data,RAM_READ.text/{3:X8}' -f $boot,($boot+0x200),($boot+0x400),($boot+0x1000)}else{'RESET/00000000,EIINTTBL.const/00000200,.const,.INIT_DSEC.const,.INIT_BSEC.const,.text,.data,RAM_READ.text,R_FCL_CODE_ROM.text,R_FCL_CONST.const,R_FCL_CODE_USRINT.text,R_FCL_CODE_USR.text,R_FCL_CODE_RAM.text,R_FCL_CODE_ROMRAM.text,R_FCL_CODE_RAM_EX_PROT.text/00000400'}
    $start+=if($app){',.data.R,.bss,.stack.bss/FEDD0000,READ_RAM.bss/FEDF7000'}else{',.data.R,.bss,R_FCL_DATA.bss,.stack.bss/FEDD0000,READ_RAM.bss/FEDF7000,FCL_RESERVED.bss/FEDF8000'}
    if($project.SelectSingleNode('//LinkOptionStart-0').InnerText -cne $start) {throw 'Linker layout does not match boot_layout.h; use tools/set_partition.ps1 explicitly.'}
    if(!$app) {
        if($link.vector_entries -ne $count -or $link.code_origin -ne 0x400){throw 'Boot IRQ/layout manifest disagrees with selected project.'}
        $io=[IO.File]::ReadAllText((Join-Path $root 'iodefine.h'))
        $maskSource=[IO.File]::ReadAllText((Join-Path $root 'hal/device/device_irq.c'))
        for($index=0;$index -lt 12;$index++) {
            [uint64]$mask=0
            foreach($bit in [regex]::Matches($io,('\bIMR'+$index+'EIMK(\d+):1'))) {$mask += [uint64][Math]::Pow(2,([int]$bit.Groups[1].Value%32))}
            $pattern='INTC'+$(if($index -eq 0){'1'}else{'2'})+'\.IMR'+$index+'\.UINT32\s+\|=\s+0x'+$mask.ToString('X8')+'UL'
            if(!$mask -or $maskSource -notmatch $pattern){throw ('Boot IRQ mask differs from selected device: IMR'+$index)}
        }
        foreach($file in $project.SelectNodes('//Instance[Type="File"]/RelativePath')) {
            if([IO.Path]::GetExtension($file.InnerText) -ne '.c'){continue}
            $source=[IO.File]::ReadAllText((Join-Path $root $file.InnerText))
            foreach($irq in [regex]::Matches($source,'#pragma interrupt[^\r\n]*\bchannel\s*=\s*(\d+)')) {
                if([int]$irq.Groups[1].Value -ge $count){throw 'Linked IRQ exceeds selected Boot table.'}
            }
        }
    }
    $map=@{84='Device_TimerIsr'}
    foreach($channel in $map.Keys){if($channel -ge $count){throw 'Enabled IRQ exceeds selected table.'}}
    $lines=@('#include "device_platform.h"','#include "custom_func.h"',
      '#pragma interrupt Device_TimerIsr(enable=false, fpu=true, callt=false)','void Device_TimerIsr(void)','{','    Device_TickIsr();','}',
      '#pragma interrupt Device_UnhandledIsr(enable=false, fpu=true, callt=false)','void Device_UnhandledIsr(void)','{','    DI();','    for (;;)','    {','        NOP();','    }','}',
      '#pragma section const "EIINTTBL"',('void (* const INT_Vectors['+$count+'])(void) = {'))
    for($i=0;$i -lt $count;$i++) { $handler=if($map.ContainsKey($i)){$map[$i]}else{'Device_UnhandledIsr'}; $lines+=('    '+$handler+', /* '+$i+' */') }
    $lines+=@('};','#pragma section default')
    Write-Derived (Join-Path $root 'generated_projection/device_vectors.c') ($lines -join "`r`n")
    $asm="`t.section `".text`", text`r`n`t.align 4`r`n`t.public _Device_JumpAsm`r`n_Device_JumpAsm:`r`n`tdi`r`n"
    $asm+=('    mov 0x{0:X8},r10' -f ($boot+0x400))+"`r`n`tldsr r10,4,1`r`n"
    $asm+=('    mov 0x{0:X8},r10' -f ($boot+0x200))+"`r`n`tldsr r10,3,1`r`n`tstsr 5,r10,0`r`n`tmov 0x8020,r11`r`n`tor r11,r10`r`n`tldsr r10,5,0`r`n`tsynci`r`n"
    $asm+=('    mov 0x{0:X8},r10' -f $boot)+"`r`n`tjmp [r10]`r`n"
    if($app) {$asm+="`t.section `"APP_ENTRY`", text`r`n`t.align 4`r`n`tjr32 __start`r`n"}
    Write-Derived (Join-Path $root 'generated_projection/device_entry.asm') $asm
    Write-Host ('S4 '+$(if($app){'App'}else{'Boot'})+' contract valid; Boot='+($boot/1024)+'KiB, X1=16MHz, CPU=120MHz, no communication interface.')
    exit 0
}
& (Join-Path $PSScriptRoot 'package_image.ps1')
if($LASTEXITCODE) {exit $LASTEXITCODE}
