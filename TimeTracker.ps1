Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase

# ── Paths ────────────────────────────────────────────────────────────────────
$script:scriptDir   = Split-Path -Parent $MyInvocation.MyCommand.Path
$script:clientsFile = Join-Path $script:scriptDir "clients.json"
$script:logFile     = Join-Path $script:scriptDir "log.json"
$script:prefsFile   = Join-Path $script:scriptDir "prefs.json"

# ── Helpers ──────────────────────────────────────────────────────────────────
function Load-Clients {
    if (-not (Test-Path $script:clientsFile)) {
        '{ "clients": [] }' | Set-Content $script:clientsFile
        Write-Output -NoEnumerate ([System.Collections.ArrayList]::new())
        return
    }
    $raw  = Get-Content $script:clientsFile -Raw | ConvertFrom-Json
    $list = [System.Collections.ArrayList]::new()
    foreach ($c in $raw.clients) {
        $projects = [System.Collections.Generic.List[string]]::new()
        foreach ($p in $c.projects) { $projects.Add($p) }
        $obj = [PSCustomObject]@{ name = $c.name; projects = $projects }
        $list.Add($obj) | Out-Null
    }
    Write-Output -NoEnumerate $list
}

function Save-Clients {
    $output = @{ clients = @( $script:clients | ForEach-Object {
        @{ name = $_.name; projects = @($_.projects) }
    })}
    $output | ConvertTo-Json -Depth 5 | Set-Content $script:clientsFile
}

function Load-Log {
    $empty = [System.Collections.ArrayList]::new()
    if (-not (Test-Path $script:logFile)) {
        "[]" | Set-Content $script:logFile
        Write-Output -NoEnumerate $empty
        return
    }
    try {
        $raw = Get-Content $script:logFile -Raw
        if (-not $raw -or -not $raw.Trim()) { Write-Output -NoEnumerate $empty; return }
        $parsed = $raw.Trim() | ConvertFrom-Json
        if (-not $parsed) { Write-Output -NoEnumerate $empty; return }
        # ConvertFrom-Json returns a single object for a 1-element array,
        # so always wrap in @() before casting to ArrayList
        Write-Output -NoEnumerate ([System.Collections.ArrayList]@($parsed))
    } catch {
        Write-Output -NoEnumerate $empty
    }
}

function Save-Log($entries) {
    if ($entries.Count -eq 0) {
        "[]" | Set-Content $script:logFile
    } else {
        $entries | ConvertTo-Json -Depth 5 | Set-Content $script:logFile
    }
}

function Load-Prefs {
    if (Test-Path $script:prefsFile) {
        return Get-Content $script:prefsFile -Raw | ConvertFrom-Json
    }
    return $null
}

function Save-Prefs($client, $project) {
    @{ lastClient = $client; lastProject = $project } | ConvertTo-Json | Set-Content $script:prefsFile
}

# ── Simple input dialog ───────────────────────────────────────────────────────
# Returns the entered string, or $null if cancelled.
# Result is stored in $dlg.Tag to survive PS closure scoping.
function Show-InputDialog {
    param($Owner, $Title, $Prompt, $SubText = $null, $Height = 200)

    [xml]$xaml = @"
<Window
    xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
    xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
    Title="$Title" Width="360" Height="$Height"
    ResizeMode="NoResize" WindowStartupLocation="CenterOwner"
    Background="#EEEEF2" FontFamily="Segoe UI" FontSize="13">

    <Window.Resources>
        <Style x:Key="DlgPrimary" TargetType="Button">
            <Setter Property="Foreground" Value="White"/>
            <Setter Property="FontSize" Value="13"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" CornerRadius="7" Background="#4F46E5">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#4338CA"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#3730A3"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <Style x:Key="DlgSecondary" TargetType="Button">
            <Setter Property="Foreground" Value="#374151"/>
            <Setter Property="FontSize" Value="13"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" CornerRadius="7" Background="White"
                                BorderBrush="#E5E7EB" BorderThickness="1.5">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#F9FAFB"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#F3F4F6"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
    </Window.Resources>

    <Border Background="White" Margin="10,8,10,10" CornerRadius="10"
            BorderBrush="#E5E7EB" BorderThickness="1">
        <Border.Effect>
            <DropShadowEffect Color="#000000" Opacity="0.06" BlurRadius="12" ShadowDepth="1" Direction="270"/>
        </Border.Effect>
        <Grid Margin="20,16,20,16">
            <Grid.RowDefinitions>
                <RowDefinition Height="Auto"/>
                <RowDefinition Height="10"/>
                <RowDefinition Height="Auto"/>
                <RowDefinition Height="10"/>
                <RowDefinition Height="Auto"/>
                <RowDefinition Height="18"/>
                <RowDefinition Height="Auto"/>
            </Grid.RowDefinitions>
            <TextBlock Grid.Row="0" Name="tbSubText" Foreground="#6B7280" FontSize="11"
                       FontWeight="SemiBold" TextWrapping="Wrap"/>
            <TextBlock Grid.Row="2" Text="$Prompt" Foreground="#374151" FontSize="12" FontWeight="SemiBold"/>
            <Border Grid.Row="4" CornerRadius="6" Background="White"
                    BorderBrush="#E5E7EB" BorderThickness="1.5" Height="36" Padding="10,0">
                <TextBox Name="txtInput" BorderThickness="0" Background="Transparent"
                         VerticalAlignment="Center" Foreground="#111827" CaretBrush="#4F46E5"/>
            </Border>
            <Grid Grid.Row="6">
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="10"/>
                    <ColumnDefinition Width="*"/>
                </Grid.ColumnDefinitions>
                <Button Name="btnOk"     Grid.Column="0" Content="Add"    Height="34"
                        Style="{StaticResource DlgPrimary}"/>
                <Button Name="btnCancel" Grid.Column="2" Content="Cancel" Height="34"
                        Style="{StaticResource DlgSecondary}"/>
            </Grid>
        </Grid>
    </Border>
</Window>
"@
    $reader    = [System.Xml.XmlNodeReader]::new($xaml)
    $dlg       = [System.Windows.Markup.XamlReader]::Load($reader)
    $dlg.Owner = $Owner
    $dlg.Tag   = $null   # result stored here — avoids closure scoping issues

    $tbSubText = $dlg.FindName("tbSubText")
    $txtInput  = $dlg.FindName("txtInput")
    $btnOk     = $dlg.FindName("btnOk")
    $btnCancel = $dlg.FindName("btnCancel")

    if ($SubText) {
        $tbSubText.Text = $SubText
    } else {
        $tbSubText.Visibility = "Collapsed"
    }

    $btnOk.Add_Click({
        $v = $txtInput.Text.Trim()
        if ($v) {
            $dlg.Tag = $v
            $dlg.Close()
        } else {
            [System.Windows.MessageBox]::Show(
                "Please enter a value.", "Validation", "OK", "Warning") | Out-Null
        }
    })

    $btnCancel.Add_Click({ $dlg.Close() })

    $txtInput.Add_KeyDown({
        param($s, $e)
        if ($e.Key -eq "Return") {
            $btnOk.RaiseEvent(
                [System.Windows.RoutedEventArgs]::new(
                    [System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        }
    })

    $txtInput.Focus() | Out-Null
    $dlg.ShowDialog() | Out-Null

    return $dlg.Tag
}

# ── Dropdown reload helpers ───────────────────────────────────────────────────
function Reload-ClientDropdown {
    param($preserve = $null)
    $script:cmbClient.ItemsSource = $null
    $script:cmbClient.ItemsSource = $script:clients
    if ($preserve) {
        $match = $script:clients | Where-Object { $_.name -eq $preserve } | Select-Object -First 1
        if ($match) { $script:cmbClient.SelectedItem = $match }
    }
}

function Reload-ProjectDropdown {
    param($clientObj, $preserve = $null)
    $script:cmbProject.ItemsSource = $null
    if ($clientObj) {
        $script:btnAddProject.IsEnabled = $true
        if ($clientObj.projects -and $clientObj.projects.Count -gt 0) {
            $script:cmbProject.ItemsSource = $clientObj.projects
            $script:cmbProject.IsEnabled   = $true
            if ($preserve -and $clientObj.projects.Contains($preserve)) {
                $script:cmbProject.SelectedItem = $preserve
            }
        } else {
            $script:cmbProject.IsEnabled = $false
        }
    } else {
        $script:cmbProject.IsEnabled    = $false
        $script:btnAddProject.IsEnabled = $false
    }
}

# ── Timesheet helpers ────────────────────────────────────────────────────────

function Get-WeekMonday {
    param([DateTime]$date)
    $dow = [int]$date.DayOfWeek          # 0=Sun … 6=Sat
    return $date.AddDays(-(($dow + 6) % 7)).Date
}

function Format-Duration {
    param([string]$t)
    if ($t -match '^(\d+):(\d{2})$') {
        $h = [int]$Matches[1]; $m = [int]$Matches[2]
        if ($m -eq 0) { return "${h}h" }
        return "${h}h ${m}m"
    }
    return $t
}

function Get-TotalMinutes {
    param([string]$t)
    if ($t -match '^(\d+):(\d{2})$') {
        return [int]$Matches[1] * 60 + [int]$Matches[2]
    }
    return 0
}

function Minutes-ToDisplay {
    param([int]$mins)
    if ($mins -eq 0) { return "0h" }
    $h = [Math]::Floor($mins / 60); $r = $mins % 60
    if ($r -eq 0) { return "${h}h" }
    return "${h}h ${r}m"
}

function New-Brush {
    param([string]$hex)
    [System.Windows.Media.BrushConverter]::new().ConvertFromString($hex)
}

function Build-EntryCard {
    param($entry)

    $card = [System.Windows.Controls.Border]::new()
    $card.Background       = New-Brush "#FFFFFF"
    $card.BorderBrush      = New-Brush "#E5E7EB"
    $card.BorderThickness  = [System.Windows.Thickness]::new(1)
    $card.CornerRadius     = [System.Windows.CornerRadius]::new(6)
    $card.Margin           = [System.Windows.Thickness]::new(0, 0, 0, 6)
    $card.Padding          = [System.Windows.Thickness]::new(8, 6, 8, 6)
    $card.ToolTip          = $entry.description

    $sp = [System.Windows.Controls.StackPanel]::new()

    # Hours
    $tbHrs = [System.Windows.Controls.TextBlock]::new()
    $tbHrs.Text       = Format-Duration $entry.time
    $tbHrs.FontSize   = 11
    $tbHrs.FontWeight = [System.Windows.FontWeights]::SemiBold
    $tbHrs.Foreground = New-Brush "#4F46E5"
    $sp.Children.Add($tbHrs) | Out-Null

    # Client
    $tbClient = [System.Windows.Controls.TextBlock]::new()
    $tbClient.Text        = $entry.client
    $tbClient.FontSize    = 11
    $tbClient.FontWeight  = [System.Windows.FontWeights]::SemiBold
    $tbClient.Foreground  = New-Brush "#111827"
    $tbClient.TextWrapping = [System.Windows.TextWrapping]::Wrap
    $sp.Children.Add($tbClient) | Out-Null

    # Project
    $tbProj = [System.Windows.Controls.TextBlock]::new()
    $tbProj.Text         = $entry.project
    $tbProj.FontSize     = 10
    $tbProj.Foreground   = New-Brush "#6B7280"
    $tbProj.TextWrapping = [System.Windows.TextWrapping]::Wrap
    $tbProj.Margin       = [System.Windows.Thickness]::new(0, 2, 0, 0)
    $sp.Children.Add($tbProj) | Out-Null

    # Description (truncated; full text in tooltip on card)
    $tbDesc = [System.Windows.Controls.TextBlock]::new()
    $flat = ($entry.description -replace "`r`n|`r|`n", " ")
    $descText            = if ($flat.Length -gt 80) { $flat.Substring(0, 77) + "..." } else { $flat }
    $tbDesc.Text         = $descText
    $tbDesc.FontSize     = 10
    $tbDesc.Foreground   = New-Brush "#9CA3AF"
    $tbDesc.TextWrapping = [System.Windows.TextWrapping]::Wrap
    $tbDesc.Margin       = [System.Windows.Thickness]::new(0, 3, 0, 0)
    $sp.Children.Add($tbDesc) | Out-Null

    $card.Child = $sp
    return $card
}

function Populate-TimesheetGrid {
    param($sheetGrid, $tbWeekTotal, [DateTime]$monday)

    $sheetGrid.Children.Clear()
    $log      = Load-Log
    $today    = [DateTime]::Today
    $dayNames = @('MON','TUE','WED','THU','FRI','SAT','SUN')
    $weekMins = 0

    for ($col = 0; $col -lt 7; $col++) {
        $dayDate = $monday.AddDays($col)
        $isToday = ($dayDate -eq $today)
        $dayStr  = $dayDate.ToString("yyyy-MM-dd")
        $entries = @($log | Where-Object { $_ -and $_.date -eq $dayStr })
        $dayMins = 0
        foreach ($e in $entries) { $dayMins += Get-TotalMinutes $e.time }
        $weekMins += $dayMins

        # Outer border (right separator between columns)
        $outerBorder = [System.Windows.Controls.Border]::new()
        $outerBorder.BorderBrush     = New-Brush "#E5E7EB"
        $rightBorder = if ($col -lt 6) { 1 } else { 0 }
        $outerBorder.BorderThickness = [System.Windows.Thickness]::new(0, 0, $rightBorder, 0)

        $dock = [System.Windows.Controls.DockPanel]::new()
        $dock.LastChildFill = $true
        $outerBorder.Child = $dock

        # ── Day header ──────────────────────────────────────────────────────
        $hdrBg  = if ($isToday) {"#EEF2FF"} else {"#F9FAFB"}
        $hdrFg  = if ($isToday) {"#4F46E5"} else {"#111827"}
        $lblFg  = if ($isToday) {"#4F46E5"} else {"#9CA3AF"}

        $hdr = [System.Windows.Controls.Border]::new()
        $hdr.Background      = New-Brush $hdrBg
        $hdr.BorderBrush     = New-Brush "#E5E7EB"
        $hdr.BorderThickness = [System.Windows.Thickness]::new(0, 0, 0, 1)
        $hdr.Padding         = [System.Windows.Thickness]::new(6, 8, 6, 8)
        [System.Windows.Controls.DockPanel]::SetDock($hdr, [System.Windows.Controls.Dock]::Top)

        $hdrSp = [System.Windows.Controls.StackPanel]::new()
        $hdrSp.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Center

        $t1 = [System.Windows.Controls.TextBlock]::new()
        $t1.Text                = $dayNames[$col]
        $t1.FontSize            = 9
        $t1.FontWeight          = [System.Windows.FontWeights]::SemiBold
        $t1.Foreground          = New-Brush $lblFg
        $t1.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Center
        $hdrSp.Children.Add($t1) | Out-Null

        $t2 = [System.Windows.Controls.TextBlock]::new()
        $t2.Text                = $dayDate.ToString("d MMM")
        $t2.FontSize            = 13
        $t2.FontWeight          = [System.Windows.FontWeights]::SemiBold
        $t2.Foreground          = New-Brush $hdrFg
        $t2.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Center
        $hdrSp.Children.Add($t2) | Out-Null

        $hdr.Child = $hdrSp
        $dock.Children.Add($hdr) | Out-Null

        # ── Day total footer ─────────────────────────────────────────────────
        $totBg = if ($isToday) {"#EEF2FF"} else {"#F9FAFB"}
        $totFg = if ($dayMins -gt 0) {"#4F46E5"} else {"#D1D5DB"}

        $totBorder = [System.Windows.Controls.Border]::new()
        $totBorder.Background      = New-Brush $totBg
        $totBorder.BorderBrush     = New-Brush "#E5E7EB"
        $totBorder.BorderThickness = [System.Windows.Thickness]::new(0, 1, 0, 0)
        $totBorder.Padding         = [System.Windows.Thickness]::new(6, 7, 6, 7)
        [System.Windows.Controls.DockPanel]::SetDock($totBorder, [System.Windows.Controls.Dock]::Bottom)

        $totTb = [System.Windows.Controls.TextBlock]::new()
        $totText                   = if ($dayMins -gt 0) { Minutes-ToDisplay $dayMins } else { "-" }
        $totTb.Text                = $totText
        $totTb.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Center
        $totTb.FontWeight          = [System.Windows.FontWeights]::SemiBold
        $totTb.FontSize            = 12
        $totTb.Foreground          = New-Brush $totFg
        $totBorder.Child = $totTb
        $dock.Children.Add($totBorder) | Out-Null

        # ── Entry scroll area ────────────────────────────────────────────────
        $sv = [System.Windows.Controls.ScrollViewer]::new()
        $sv.VerticalScrollBarVisibility   = [System.Windows.Controls.ScrollBarVisibility]::Auto
        $sv.HorizontalScrollBarVisibility = [System.Windows.Controls.ScrollBarVisibility]::Disabled
        $sv.Padding = [System.Windows.Thickness]::new(6, 6, 6, 0)

        $sp = [System.Windows.Controls.StackPanel]::new()

        if ($entries.Count -gt 0) {
            foreach ($e in $entries) { $sp.Children.Add((Build-EntryCard $e)) | Out-Null }
        } else {
            $emptyTb = [System.Windows.Controls.TextBlock]::new()
            $emptyTb.Text                = "No entries"
            $emptyTb.Foreground          = New-Brush "#D1D5DB"
            $emptyTb.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Center
            $emptyTb.Margin              = [System.Windows.Thickness]::new(0, 20, 0, 0)
            $emptyTb.FontSize            = 11
            $sp.Children.Add($emptyTb) | Out-Null
        }

        $sv.Content = $sp
        $dock.Children.Add($sv) | Out-Null

        [System.Windows.Controls.Grid]::SetColumn($outerBorder, $col)
        $sheetGrid.Children.Add($outerBorder) | Out-Null
    }

    $tbWeekTotal.Text = "Week Total:  $(Minutes-ToDisplay $weekMins)"
}

function Show-WeeklyTimesheet {
    param($Owner)

    [xml]$tsXaml = @"
<Window
    xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
    xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
    Title="Weekly Timesheet"
    Width="1160" Height="720"
    MinWidth="900" MinHeight="480"
    WindowStartupLocation="CenterOwner"
    Background="#EEEEF2"
    FontFamily="Segoe UI" FontSize="13">
    <Grid>
        <Grid.RowDefinitions>
            <RowDefinition Height="58"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="46"/>
        </Grid.RowDefinitions>

        <!-- Header bar -->
        <Border Grid.Row="0" Background="#4F46E5">
            <Grid Margin="20,0,20,0">
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="Auto"/>
                    <ColumnDefinition Width="*"/>
                </Grid.ColumnDefinitions>
                <TextBlock Grid.Column="0" Text="Weekly Timesheet"
                           VerticalAlignment="Center"
                           FontSize="17" FontWeight="SemiBold" Foreground="White"/>
                <StackPanel Grid.Column="1" Orientation="Horizontal"
                            HorizontalAlignment="Right" VerticalAlignment="Center">
                    <TextBlock Text="Week:" Foreground="White" VerticalAlignment="Center"
                               FontSize="12" Margin="0,0,8,0"/>
                    <ComboBox Name="cmbWeek" Width="300" Height="30"
                              VerticalContentAlignment="Center"
                              Background="White" Foreground="#111827"
                              DisplayMemberPath="Label"/>
                </StackPanel>
            </Grid>
        </Border>

        <!-- Seven-column day grid -->
        <Grid Grid.Row="1" Name="sheetGrid" Background="White">
            <Grid.ColumnDefinitions>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="*"/>
            </Grid.ColumnDefinitions>
        </Grid>

        <!-- Week total footer -->
        <Border Grid.Row="2" Background="#F5F3FF"
                BorderBrush="#E5E7EB" BorderThickness="0,1,0,0">
            <TextBlock Name="tbWeekTotal"
                       HorizontalAlignment="Center" VerticalAlignment="Center"
                       FontSize="14" FontWeight="SemiBold" Foreground="#4F46E5"/>
        </Border>
    </Grid>
</Window>
"@

    $tsReader    = [System.Xml.XmlNodeReader]::new($tsXaml)
    $tsWin       = [System.Windows.Markup.XamlReader]::Load($tsReader)
    $tsWin.Owner = $Owner

    $script:ts_cmbWeek     = $tsWin.FindName("cmbWeek")
    $script:ts_sheetGrid   = $tsWin.FindName("sheetGrid")
    $script:ts_tbWeekTotal = $tsWin.FindName("tbWeekTotal")

    # Build the week list (current week first, back to the earliest logged entry)
    $today  = [DateTime]::Today
    $curMon = Get-WeekMonday $today
    $log    = Load-Log

    $earliestMon = $curMon
    if ($log.Count -gt 0) {
        $dates = @($log | Where-Object { $_ } | ForEach-Object {
            [DateTime]::ParseExact($_.date, "yyyy-MM-dd",
                [System.Globalization.CultureInfo]::InvariantCulture)
        })
        if ($dates.Count -gt 0) {
            $earliestMon = Get-WeekMonday ($dates | Sort-Object | Select-Object -First 1)
        }
    }

    $weekItems = [System.Collections.ArrayList]::new()
    $mon = $curMon
    while ($mon -ge $earliestMon) {
        $sun   = $mon.AddDays(6)
        $label = "$($mon.ToString('dd MMM')) - $($sun.ToString('dd MMM yyyy'))"
        if ($mon -eq $curMon) { $label += "  (this week)" }
        $weekItems.Add([PSCustomObject]@{ Label = $label; Monday = $mon }) | Out-Null
        $mon = $mon.AddDays(-7)
    }

    $script:ts_cmbWeek.ItemsSource   = $weekItems
    $script:ts_cmbWeek.SelectedIndex = 0

    Populate-TimesheetGrid -sheetGrid $script:ts_sheetGrid `
                           -tbWeekTotal $script:ts_tbWeekTotal `
                           -monday $curMon

    $script:ts_cmbWeek.Add_SelectionChanged({
        $item = $script:ts_cmbWeek.SelectedItem
        if ($item) {
            Populate-TimesheetGrid -sheetGrid $script:ts_sheetGrid `
                                   -tbWeekTotal $script:ts_tbWeekTotal `
                                   -monday $item.Monday
        }
    })

    $tsWin.ShowDialog() | Out-Null
}

# ── Main Window XAML ──────────────────────────────────────────────────────────
[xml]$mainXaml = @"
<Window
    xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
    xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
    Title="Time Tracker"
    Width="620" Height="500"
    ResizeMode="NoResize"
    WindowStartupLocation="CenterScreen"
    Topmost="True"
    Background="#EEEEF2"
    FontFamily="Segoe UI"
    FontSize="13">

    <Window.Resources>

        <!-- Field label -->
        <Style x:Key="Lbl" TargetType="TextBlock">
            <Setter Property="Foreground" Value="#6B7280"/>
            <Setter Property="FontSize" Value="10"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Margin" Value="0,0,0,5"/>
        </Style>

        <!-- Single-line TextBox with rounded border + indigo focus ring -->
        <Style x:Key="Fld" TargetType="TextBox">
            <Setter Property="Height" Value="34"/>
            <Setter Property="Foreground" Value="#111827"/>
            <Setter Property="CaretBrush" Value="#4F46E5"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="TextBox">
                        <Border x:Name="bd" CornerRadius="6" Background="White"
                                BorderBrush="#E5E7EB" BorderThickness="1.5" Padding="10,0">
                            <ScrollViewer x:Name="PART_ContentHost" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsFocused" Value="True">
                                <Setter TargetName="bd" Property="BorderBrush" Value="#4F46E5"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <!-- Outline buttons (Now / + Add Client / + Add Project) -->
        <Style x:Key="SmallBtn" TargetType="Button">
            <Setter Property="Height" Value="34"/>
            <Setter Property="Padding" Value="12,0"/>
            <Setter Property="FontSize" Value="12"/>
            <Setter Property="Foreground" Value="#374151"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" CornerRadius="6" Background="White"
                                BorderBrush="#E5E7EB" BorderThickness="1.5" Padding="12,0">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#F5F3FF"/>
                                <Setter TargetName="bd" Property="BorderBrush" Value="#4F46E5"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#EDE9FE"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="bd" Property="Background" Value="#F9FAFB"/>
                                <Setter TargetName="bd" Property="BorderBrush" Value="#E5E7EB"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
            <Style.Triggers>
                <Trigger Property="IsEnabled" Value="False">
                    <Setter Property="Foreground" Value="#D1D5DB"/>
                </Trigger>
            </Style.Triggers>
        </Style>

        <!-- Primary / Save button -->
        <Style x:Key="PrimaryBtn" TargetType="Button">
            <Setter Property="Height" Value="38"/>
            <Setter Property="Foreground" Value="White"/>
            <Setter Property="FontSize" Value="13"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" CornerRadius="8" Background="#4F46E5">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#4338CA"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#3730A3"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <!-- Secondary / Cancel button -->
        <Style x:Key="SecondaryBtn" TargetType="Button">
            <Setter Property="Height" Value="38"/>
            <Setter Property="Foreground" Value="#374151"/>
            <Setter Property="FontSize" Value="13"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" CornerRadius="8" Background="White"
                                BorderBrush="#E5E7EB" BorderThickness="1.5">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#F9FAFB"/>
                                <Setter TargetName="bd" Property="BorderBrush" Value="#D1D5DB"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#F3F4F6"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
    </Window.Resources>

    <Grid>
        <Grid.RowDefinitions>
            <RowDefinition Height="58"/>
            <RowDefinition Height="*"/>
        </Grid.RowDefinitions>

        <!-- Indigo header bar -->
        <Border Grid.Row="0" Background="#4F46E5">
            <Grid Margin="20,0,16,0">
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="Auto"/>
                    <ColumnDefinition Width="*"/>
                </Grid.ColumnDefinitions>
                <TextBlock Grid.Column="0" Text="Time Tracker" VerticalAlignment="Center"
                           FontSize="17" FontWeight="SemiBold" Foreground="White"/>
                <Button Name="btnTimesheet" Grid.Column="1"
                        Content="View Timesheet"
                        HorizontalAlignment="Right" VerticalAlignment="Center"
                        Height="30" FontSize="12" FontWeight="SemiBold"
                        Foreground="White" Cursor="Hand">
                    <Button.Template>
                        <ControlTemplate TargetType="Button">
                            <Border x:Name="bd" CornerRadius="6" Padding="12,0"
                                    Background="#5B52DB" BorderBrush="#7B74E8" BorderThickness="1">
                                <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                            </Border>
                            <ControlTemplate.Triggers>
                                <Trigger Property="IsMouseOver" Value="True">
                                    <Setter TargetName="bd" Property="Background" Value="#4940C8"/>
                                </Trigger>
                                <Trigger Property="IsPressed" Value="True">
                                    <Setter TargetName="bd" Property="Background" Value="#3D35B5"/>
                                </Trigger>
                            </ControlTemplate.Triggers>
                        </ControlTemplate>
                    </Button.Template>
                </Button>
            </Grid>
        </Border>

        <!-- White content card -->
        <Border Grid.Row="1" Background="White" Margin="14,12,14,14" CornerRadius="10"
                BorderBrush="#E5E7EB" BorderThickness="1">
            <Border.Effect>
                <DropShadowEffect Color="#000000" Opacity="0.07" BlurRadius="14"
                                  ShadowDepth="1" Direction="270"/>
            </Border.Effect>
            <Grid Margin="22,18,22,18">
                <Grid.RowDefinitions>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="12"/>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="10"/>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="10"/>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="14"/>
                    <RowDefinition Height="Auto"/>
                </Grid.RowDefinitions>

                <!-- Time Worked -->
                <StackPanel Grid.Row="0">
                    <TextBlock Style="{StaticResource Lbl}" Text="TIME WORKED"/>
                    <StackPanel Orientation="Horizontal">
                        <TextBox Name="txtDate" Width="120" Style="{StaticResource Fld}" TextAlignment="Center"/>
                        <TextBox Name="txtTime" Width="80" Margin="8,0,0,0" Style="{StaticResource Fld}" TextAlignment="Center"/>
                        <Button  Name="btnNow" Content="&#x23F1; Now" Margin="8,0,0,0"
                                 Style="{StaticResource SmallBtn}" Width="80"/>
                    </StackPanel>
                </StackPanel>

                <!-- Client -->
                <StackPanel Grid.Row="2">
                    <TextBlock Style="{StaticResource Lbl}" Text="CLIENT"/>
                    <StackPanel Orientation="Horizontal">
                        <ComboBox Name="cmbClient" Width="386" Height="34" Padding="8,0"
                                  BorderBrush="#E5E7EB" BorderThickness="1.5" Background="White"
                                  VerticalContentAlignment="Center" DisplayMemberPath="name"/>
                        <Button Name="btnAddClient" Content="+ Add Client" Margin="8,0,0,0"
                                Style="{StaticResource SmallBtn}"/>
                    </StackPanel>
                </StackPanel>

                <!-- Project -->
                <StackPanel Grid.Row="4">
                    <TextBlock Style="{StaticResource Lbl}" Text="PROJECT"/>
                    <StackPanel Orientation="Horizontal">
                        <ComboBox Name="cmbProject" Width="386" Height="34" Padding="8,0"
                                  BorderBrush="#E5E7EB" BorderThickness="1.5" Background="White"
                                  VerticalContentAlignment="Center" IsEnabled="False"/>
                        <Button Name="btnAddProject" Content="+ Add Project" Margin="8,0,0,0"
                                Style="{StaticResource SmallBtn}" IsEnabled="False"/>
                    </StackPanel>
                </StackPanel>

                <!-- Description -->
                <StackPanel Grid.Row="6">
                    <TextBlock Style="{StaticResource Lbl}" Text="DESCRIPTION OF WORK DONE"/>
                    <TextBox Name="txtDescription" Height="72" AcceptsReturn="True"
                             TextWrapping="Wrap" VerticalScrollBarVisibility="Auto"
                             FontFamily="Segoe UI" FontSize="13" Foreground="#111827"
                             CaretBrush="#4F46E5">
                        <TextBox.Template>
                            <ControlTemplate TargetType="TextBox">
                                <Border x:Name="bd" CornerRadius="6" Background="White"
                                        BorderBrush="#E5E7EB" BorderThickness="1.5" Padding="10,8">
                                    <ScrollViewer x:Name="PART_ContentHost"/>
                                </Border>
                                <ControlTemplate.Triggers>
                                    <Trigger Property="IsFocused" Value="True">
                                        <Setter TargetName="bd" Property="BorderBrush" Value="#4F46E5"/>
                                    </Trigger>
                                </ControlTemplate.Triggers>
                            </ControlTemplate>
                        </TextBox.Template>
                    </TextBox>
                </StackPanel>

                <!-- Action buttons -->
                <Grid Grid.Row="8">
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="12"/>
                        <ColumnDefinition Width="*"/>
                    </Grid.ColumnDefinitions>
                    <Button Name="btnSave"   Grid.Column="0" Content="Save Entry" Style="{StaticResource PrimaryBtn}"/>
                    <Button Name="btnCancel" Grid.Column="2" Content="Cancel"     Style="{StaticResource SecondaryBtn}"/>
                </Grid>
            </Grid>
        </Border>
    </Grid>
</Window>
"@

# ── Instantiate main window ───────────────────────────────────────────────────
$reader = [System.Xml.XmlNodeReader]::new($mainXaml)
$window = [System.Windows.Markup.XamlReader]::Load($reader)

# All controls in $script: scope so event handler closures can reach them
$script:cmbClient      = $window.FindName("cmbClient")
$script:cmbProject     = $window.FindName("cmbProject")
$script:btnAddClient   = $window.FindName("btnAddClient")
$script:btnAddProject  = $window.FindName("btnAddProject")
$script:txtDescription = $window.FindName("txtDescription")
$script:txtDate        = $window.FindName("txtDate")
$script:txtTime        = $window.FindName("txtTime")
$btnNow                = $window.FindName("btnNow")
$btnSave               = $window.FindName("btnSave")
$btnCancel             = $window.FindName("btnCancel")
$btnTimesheet          = $window.FindName("btnTimesheet")

# ── Load data & set defaults ──────────────────────────────────────────────────
$script:clients      = Load-Clients
$script:txtDate.Text = [DateTime]::Today.ToString("yyyy-MM-dd")
$script:txtTime.Text = "00:00"

Reload-ClientDropdown

$prefs = Load-Prefs
if ($prefs -and $prefs.lastClient) {
    $lastClient = $script:clients | Where-Object { $_.name -eq $prefs.lastClient } | Select-Object -First 1
    if ($lastClient) {
        $script:cmbClient.SelectedItem = $lastClient
        Reload-ProjectDropdown -clientObj $lastClient -preserve $prefs.lastProject
    }
}

# ── Wire up events ────────────────────────────────────────────────────────────
$btnNow.Add_Click({
    $script:txtDate.Text = [DateTime]::Today.ToString("yyyy-MM-dd")
    $script:txtTime.Text = "00:00"
})

$script:cmbClient.Add_SelectionChanged({
    Reload-ProjectDropdown -clientObj $script:cmbClient.SelectedItem
})

$script:btnAddClient.Add_Click({
    $newName = Show-InputDialog -Owner $window -Title "Add Client" -Prompt "Client Name" -Height 220
    if (-not $newName) { return }

    $exists = $script:clients | Where-Object { $_.name -eq $newName } | Select-Object -First 1
    if ($exists) {
        [System.Windows.MessageBox]::Show(
            "Client '$newName' already exists.", "Duplicate", "OK", "Warning") | Out-Null
        return
    }

    $newClient = [PSCustomObject]@{
        name     = $newName
        projects = [System.Collections.Generic.List[string]]::new()
    }
    $script:clients.Add($newClient) | Out-Null
    Save-Clients
    Reload-ClientDropdown -preserve $newName
})

$script:btnAddProject.Add_Click({
    $clientObj = $script:cmbClient.SelectedItem
    if (-not $clientObj) { return }

    $newName = Show-InputDialog `
        -Owner   $window `
        -Title   "Add Project" `
        -Prompt  "Project Name" `
        -SubText "Adding project for: $($clientObj.name)" `
        -Height  250

    if (-not $newName) { return }

    if ($clientObj.projects.Contains($newName)) {
        [System.Windows.MessageBox]::Show(
            "Project '$newName' already exists for $($clientObj.name).",
            "Duplicate", "OK", "Warning") | Out-Null
        return
    }

    $clientObj.projects.Add($newName)
    Save-Clients
    Reload-ProjectDropdown -clientObj $clientObj -preserve $newName
})

$btnSave.Add_Click({
    # Validate date
    $parsedDate = [DateTime]::MinValue
    $dateTxt    = $script:txtDate.Text.Trim()
    $dateOk     = [DateTime]::TryParseExact(
                      $dateTxt, "yyyy-MM-dd",
                      [System.Globalization.CultureInfo]::InvariantCulture,
                      [System.Globalization.DateTimeStyles]::None,
                      [ref]$parsedDate)
    if (-not $dateOk) {
        [System.Windows.MessageBox]::Show(
            "Please enter date as yyyy-MM-dd.", "Validation", "OK", "Warning") | Out-Null
        return
    }

    # Validate time
    $timeTxt = $script:txtTime.Text.Trim()
    if ($timeTxt -notmatch '^\d{1,2}:\d{2}$') {
        [System.Windows.MessageBox]::Show(
            "Please enter time as HH:MM.", "Validation", "OK", "Warning") | Out-Null
        return
    }

    # Validate client
    $clientObj = $script:cmbClient.SelectedItem
    if (-not $clientObj) {
        [System.Windows.MessageBox]::Show(
            "Please select a client.", "Validation", "OK", "Warning") | Out-Null
        return
    }

    # Validate project
    $projectName = $script:cmbProject.SelectedItem
    if (-not $projectName) {
        [System.Windows.MessageBox]::Show(
            "Please select a project.", "Validation", "OK", "Warning") | Out-Null
        return
    }

    # Validate description
    $desc = $script:txtDescription.Text.Trim()
    if (-not $desc) {
        [System.Windows.MessageBox]::Show(
            "Please enter a description.", "Validation", "OK", "Warning") | Out-Null
        return
    }

    $clientName  = $clientObj.name
    $projectStr  = $projectName.ToString()

    $entry = [PSCustomObject]@{
        id          = [System.Guid]::NewGuid().ToString()
        date        = $parsedDate.ToString("yyyy-MM-dd")
        time        = $timeTxt
        client      = $clientName
        project     = $projectStr
        description = $desc
        logged      = [DateTime]::Now.ToString("o")
    }

    $log = Load-Log
    $log.Add($entry) | Out-Null
    Save-Log $log

    Save-Prefs $clientName $projectStr

    $window.Close()
})

$btnCancel.Add_Click({ $window.Close() })

$btnTimesheet.Add_Click({ Show-WeeklyTimesheet -Owner $window })

$window.Add_Loaded({ $script:txtDescription.Focus() | Out-Null })

$window.ShowDialog() | Out-Null