# Validate saved SC inputs and the selected S4 one-millisecond timebase without regeneration.
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$name=Split-Path -Leaf $root
[xml]$sc=[IO.File]::ReadAllText((Join-Path $root ($name+'.scfg')))
[xml]$project=[IO.File]::ReadAllText((Join-Path $root ($name+'.mtpj')))
$layout=[IO.File]::ReadAllText((Join-Path $root 'boot_layout.h'))
$cpu=[regex]::Match($layout,'(?m)^#define\s+DEVICE_CPU_MHZ\s+\((\d+)UL\)')
if(!$cpu.Success -or [int]$cpu.Groups[1].Value -ne 120){throw 'S4 timebase requires the reviewed120MHz CPU configuration.'}
foreach($setting in @{main_frequency='main_frequency_16';cpllckswitcher='pll1_cpllckswitcher';cllclk_divider='cllclk_divider_4';cpu_divider='cpu_divider_1';ckdivmd='ckdivmd_1'}.GetEnumerator()){
 $node=$sc.SelectSingleNode('//tool[@id="Clock"]/option[@id="'+$setting.Key+'"]')
 if(!$node -or $node.selection -cne $setting.Value){throw ('S4 timebase clock selection mismatch: '+$setting.Key)}
}
$options=@($project.SelectNodes('//DebuggerProperty-ExtraAreaProperty-ExtraArea-ExtraInformation-OptionByte0'))
if(!$options.Count){throw 'S4 timebase requires an explicit debugger OPBT0 setting.'}
foreach($option in $options){
 $opbt=[uint32]::Parse($option.InnerText,[Globalization.CultureInfo]::InvariantCulture)
 if(($opbt -band 0x1000) -eq 0){throw 'S4 timebase requires OPBT0.CKDIVMD=1 in every debugger profile.'}
}
# R01UH0684EJ0130 Table12AB.1 and Table44.22: CPUCLK_L=CPUCLK/4 when CKDIVMD=1.
[long]$clockHz=[long]$cpu.Groups[1].Value*1000000/4
[long]$compare=$clockHz/1000-1
$timer=$sc.SelectSingleNode('//configuration[@name="Config_OSTM0"]/allocatable')
$clock=$timer.SelectSingleNode('isocket[@id="countClock"]')
if(!$clock -or $clock.selection -cne 'Clock.cpuoutputl' -or
   [double]::Parse($clock.value,[Globalization.CultureInfo]::InvariantCulture) -ne $clockHz){throw 'S4 OSTM0 SC countClock must match the30MHz CPUCLK_L.'}
$mode=$timer.SelectSingleNode('option[@id="OSTMModeSetting"]')
$unit=$timer.SelectSingleNode('option[@id="comparingValueUnit"]')
$value=$timer.SelectSingleNode('option[@id="comparingValue"]/item[@id="comparingValueText"]')
if(!$mode -or $mode.selection -cne 'intervalTimerMode' -or !$unit -or $unit.selection -cne 'ms' -or !$value -or
   [double]::Parse($value.input,[Globalization.CultureInfo]::InvariantCulture) -ne 1){throw 'S4 OSTM0 SC interval must be1ms.'}
# The SC schema deliberately spells the cached count attribute "vlaue".
if([long]::Parse($value.vlaue,[Globalization.CultureInfo]::InvariantCulture) -ne $compare){throw 'S4 OSTM0 SC cached compare must match29999.'}
$header=[IO.File]::ReadAllText((Join-Path $root 'src/smc_gen/Config_OSTM0/Config_OSTM0.h'))
$actual=[regex]::Match($header,'(?m)^#define\s+_OSTM0_COMPARING_COUNTER\s+\(0x([0-9A-Fa-f]+)UL\)')
if(!$actual.Success -or [Convert]::ToUInt32($actual.Groups[1].Value,16) -ne $compare){throw 'S4 OSTM0 generated compare must match29999.'}
Write-Host 'S4 timebase valid: CPU120MHz,CKDIVMD=1,CPUCLK_L30MHz,OSTM0 CMP29999,period1ms.'
