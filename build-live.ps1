$ErrorActionPreference = 'Stop'
$liveRoot = $PSScriptRoot
$liveParts = [System.Collections.Generic.List[string]]::new()
$liveParts.Add('-- Anime Champions X dashboard. Generated from src by build-live.ps1.')
$liveParts.Add('local bundled = {}')
$liveParts.Add('bundled.AutoExecute = function()')
$liveParts.Add([IO.File]::ReadAllText((Join-Path $liveRoot 'src/Dashboard/AutoExecute.luau')))
$liveParts.Add('end')
$liveParts.Add('bundled.loader = [==[' + [IO.File]::ReadAllText((Join-Path $liveRoot 'loader.luau')) + ']==]')
foreach ($moduleName in @('Reconnect','WorldBoss','Defense', 'QuestPolicy', 'BannerLabel', 'SummonPrice', 'VibeUI', 'Pages', 'Settings', 'OrderList', 'LiveRewards', 'LiveGame', 'LiveProgression', 'LiveLoot', 'LiveRuns', 'LiveWebhook', 'LiveController', 'LiveGuard', 'LiveTargeting', 'LiveStats', 'LiveStatsModel', 'LiveLineup', 'LiveZones', 'Performance', 'Rendering', 'FarmOverlay', 'WebhookFormat')) {
    $modulePath = Join-Path $liveRoot "src/Dashboard/$moduleName.luau"
    if ($moduleName -eq 'LiveRewards') { $modulePath = Join-Path $liveRoot 'src/LiveRewards.luau' }
    if ($moduleName -eq 'LiveGame') { $modulePath = Join-Path $liveRoot 'src/LiveGame.luau' }
    if ($moduleName -in @('Reconnect','Performance','Rendering','FarmOverlay','WebhookFormat')) { $modulePath = Join-Path $liveRoot "src/$moduleName.luau" }
    if ($moduleName -in @('LiveProgression','LiveLoot','LiveRuns','LiveWebhook','LiveController','LiveGuard','LiveTargeting','LiveStats','LiveStatsModel','LiveLineup','LiveZones')) { $modulePath = Join-Path $liveRoot "src/$moduleName.luau" }
    $liveParts.Add("bundled.$moduleName = function()")
    if ($moduleName -eq 'VibeUI') {
        $liveParts.Add('local gethui = function() return game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui") end')
        $liveParts.Add('local setthreadidentity, getthreadidentity = nil, nil')
    }
    $liveParts.Add([IO.File]::ReadAllText($modulePath))
    $liveParts.Add('end')
}
$liveParts.Add([IO.File]::ReadAllText((Join-Path $liveRoot 'src/Live.client.luau')))
[IO.File]::WriteAllText((Join-Path $liveRoot 'AnimeChampionsX.luau'), ($liveParts -join "`n"), [Text.UTF8Encoding]::new($false))

# Keep the Markdown copy in sync with the standalone build.
$loaderText = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'loader.luau'))
$scriptText = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'AnimeChampionsX.luau'))
$markdown = @(
    '# Nightfall Hub', ''
    '[Setup and settings](README.md) | [Loader](loader.luau) | [Standalone source](AnimeChampionsX.luau)', ''
    'Run either the quick loader for the latest GitHub build or the complete script below.', ''
    '## Quick loader', '', '~~~~luau', $loaderText.TrimEnd([char[]]"`r`n"), '~~~~', ''
    '## Complete script', '', '~~~~luau', $scriptText.TrimEnd([char[]]"`r`n"), '~~~~', ''
)
[IO.File]::WriteAllText((Join-Path $PSScriptRoot 'NightfallHub.md'), ($markdown -join "`n"), [Text.UTF8Encoding]::new($false))
