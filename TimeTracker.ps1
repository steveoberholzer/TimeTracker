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
            <TextBlock Text="Time Tracker" VerticalAlignment="Center"
                       Margin="24,0,0,0" FontSize="17" FontWeight="SemiBold" Foreground="White"/>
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

# ── Load data & set defaults ──────────────────────────────────────────────────
$script:clients      = Load-Clients
$script:txtDate.Text = [DateTime]::Today.ToString("yyyy-MM-dd")
$script:txtTime.Text = [DateTime]::Now.ToString("HH:mm")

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
    $script:txtTime.Text = [DateTime]::Now.ToString("HH:mm")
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

$window.Add_Loaded({ $script:txtDescription.Focus() | Out-Null })

$window.ShowDialog() | Out-Null