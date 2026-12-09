#!/usr/bin/env bash
# make-vm.sh — build and boot a local Windows VM for bare-metal
# Connective testing (tests/windows-e2e.ps1 runs inside it).
#
#   ./scripts/vm/make-vm.sh install <windows.iso>   # unattended install, then shutdown
#   ./scripts/vm/make-vm.sh run                     # boot headless (SSH on 2222)
#   ./scripts/vm/make-vm.sh stop                    # ACPI shutdown
#   ./scripts/vm/make-vm.sh ssh                     # ssh into the guest
#
# Requirements: qemu-kvm, qemu-img, mtools (mformat/mcopy), openssh client.
# BIOS boot (SeaBIOS): target image is Tiny11-style patched ISOs or
# Win10 ISOs. Stock Windows 11 needs UEFI+TPM2 (OVMF + swtpm) — not
# wired here; use the LTSC eval or Tiny image for this harness.
#
# Guest: user `tester`, password $TESTER_PASS (default below; change
# it — this VM is throwaway, delete ~/vm-win10 when done).
# Networking: QEMU user-mode NAT. Guest egress works (needed for TUN
# traffic tests); SSH is forwarded to host port 2222.
set -euo pipefail

VM_DIR="${VM_DIR:-$HOME/vm-win10}"
DISK="$VM_DIR/disk.qcow2"
FLOPPY="$VM_DIR/autounattend.img"
MON="$VM_DIR/monitor.sock"
PIDFILE="$VM_DIR/qemu.pid"
TESTER_PASS="${TESTER_PASS:-Windows-Test-1!}"
RAM="${VM_RAM:-6144}"
SMP="${VM_SMP:-4}"
SSH_PORT="${VM_SSH_PORT:-2222}"

qemu_base() {
    qemu-system-x86_64 \
        -machine q35,accel=kvm \
        -accel kvm \
        -cpu host \
        -m "$RAM" -smp "$SMP" \
        -drive "file=$DISK,format=qcow2,if=ide,index=0" \
        -drive "file=$FLOPPY,format=raw,if=floppy,index=0" \
        -nic "user,hostfwd=tcp::${SSH_PORT}-:22" \
        -usb -device usb-tablet \
        -monitor "unix:$MON,server,nowait" \
        -pidfile "$PIDFILE"
}

make_floppy() {
    mkdir -p "$VM_DIR"
    local xml="$VM_DIR/autounattend.xml"
    cat > "$xml" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<unattend xmlns="urn:schemas-microsoft-com:unattend">
  <settings pass="windowsPE">
    <component name="Microsoft-Windows-Setup" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS">
      <DiskConfiguration>
        <Disk>
          <DiskID>0</DiskID>
          <WillWipeDisk>true</WillWipeDisk>
          <CreatePartitions>
            <CreatePartition wcm:action="add" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State">
              <Order>1</Order><Type>Primary</Type><Extend>true</Extend>
            </CreatePartition>
          </CreatePartitions>
          <ModifyPartitions>
            <ModifyPartition wcm:action="add" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State">
              <Order>1</Order><PartitionID>1</PartitionID>
              <Label>Windows</Label><Format>NTFS</Format><Letter>C</Letter>
            </ModifyPartition>
          </ModifyPartitions>
        </Disk>
      </DiskConfiguration>
      <ImageInstall>
        <OSImage>
          <InstallFrom>
            <MetaData wcm:action="add" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State">
              <Key>/IMAGE/INDEX</Key><Value>1</Value>
            </MetaData>
          </InstallFrom>
          <WillShowUI>OnError</WillShowUI>
        </OSImage>
      </ImageInstall>
      <UserData>
        <AcceptEula>true</AcceptEula>
        <FullName>Connective Tester</FullName>
        <Organization>Connective VM</Organization>
      </UserData>
    </component>
    <component name="Microsoft-Windows-International-Core-WinPE" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS">
      <SetupUILanguage><UILanguage>en-US</UILanguage></SetupUILanguage>
      <InputLocale>en-US</InputLocale>
      <SystemLocale>en-US</SystemLocale>
      <UILanguage>en-US</UILanguage>
      <UserLocale>en-US</UserLocale>
    </component>
  </settings>
  <settings pass="specialize">
    <component name="Microsoft-Windows-Shell-Setup" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS">
      <ComputerName>CONNECTIVE-VM</ComputerName>
      <TimeZone>UTC</TimeZone>
    </component>
  </settings>
  <settings pass="oobeSystem">
    <component name="Microsoft-Windows-Shell-Setup" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS">
      <OOBE>
        <HideEULAPage>true</HideEULAPage>
        <HideOnlineAccountScreens>true</HideOnlineAccountScreens>
        <HideWirelessSetupInOOBE>true</HideWirelessSetupInOOBE>
        <HideLocalAccountScreen>true</HideLocalAccountScreen>
        <NetworkLocation>Work</NetworkLocation>
        <ProtectYourPC>3</ProtectYourPC>
      </OOBE>
      <AutoLogon>
        <Enabled>true</Enabled>
        <Username>tester</Username>
        <Password>
          <Value>$TESTER_PASS</Value>
          <PlainText>true</PlainText>
        </Password>
      </AutoLogon>
      <UserAccounts>
        <LocalAccounts>
          <LocalAccount wcm:action="add" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State">
            <Name>tester</Name>
            <Group>Administrators</Group>
            <Password>
              <Value>$TESTER_PASS</Value>
              <PlainText>true</PlainText>
            </Password>
            <Description>Connective VM tester</Description>
          </LocalAccount>
        </LocalAccounts>
      </UserAccounts>
      <FirstLogonCommands>
        <SynchronousCommand wcm:action="add" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State">
          <Order>1</Order>
          <Description>Admins get no UAC consent prompt in the VM (token is already elevated; the prompt UI itself is stock Windows, not app code)</Description>
          <CommandLine>reg.exe add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System" /v ConsentPromptBehaviorAdmin /t REG_DWORD /d 0 /f</CommandLine>
        </SynchronousCommand>
        <SynchronousCommand wcm:action="add" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State">
          <Order>2</Order>
          <Description>Install + start OpenSSH Server and allow port 22</Description>
          <CommandLine>powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "try { Get-WindowsCapability -Online | Where-Object Name -like 'OpenSSH.Server*' | Add-WindowsCapability -Online | Out-Null } catch {}; Set-Service sshd -StartupType Automatic -ErrorAction SilentlyContinue; Start-Service sshd -ErrorAction SilentlyContinue; New-NetFirewallRule -Name sshd -DisplayName 'OpenSSH Server' -Direction Inbound -Protocol TCP -LocalPort 22 -Enabled True -ErrorAction SilentlyContinue | Out-Null"</CommandLine>
        </SynchronousCommand>
        <SynchronousCommand wcm:action="add" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State">
          <Order>3</Order>
          <Description>PSRemoting fallback remote path</Description>
          <CommandLine>powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "try { Enable-PSRemoting -Force -SkipNetworkProfileCheck | Out-Null } catch {}"</CommandLine>
        </SynchronousCommand>
        <SynchronousCommand wcm:action="add" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State">
          <Order>4</Order>
          <Description>Allow harness scripts</Description>
          <CommandLine>powershell.exe -NoProfile -Command "Set-ExecutionPolicy RemoteSigned -Scope LocalMachine -Force -ErrorAction SilentlyContinue"</CommandLine>
        </SynchronousCommand>
        <SynchronousCommand wcm:action="add" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State">
          <Order>5</Order>
          <Description>Ready marker (host polls this over SSH)</Description>
          <CommandLine>powershell.exe -NoProfile -Command "@(hostname; (Get-CimInstance Win32_OperatingSystem).Caption; (Get-CimInstance Win32_OperatingSystem).BuildNumber) -join [Environment]::NewLine | Out-File C:\vm-ready.txt -Encoding ascii"</CommandLine>
        </SynchronousCommand>
        <SynchronousCommand wcm:action="add" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State">
          <Order>6</Order>
          <Description>Clean default-apps nags irrelevant to tests</Description>
          <CommandLine>reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" /v SubscribedContent-338393Enabled /t REG_DWORD /d 0 /f</CommandLine>
        </SynchronousCommand>
      </FirstLogonCommands>
    </component>
  </settings>
</unattend>
EOF
    rm -f "$FLOPPY"
    dd if=/dev/zero of="$FLOPPY" bs=512 count=2880 status=none
    mformat -i "$FLOPPY" -f 1440 ::
    mcopy -i "$FLOPPY" "$xml" ::autounattend.xml
    echo "floppy ready: $FLOPPY (tester / $TESTER_PASS)"
}

ssh_guest() {
    # Password auth via sshpass (guest password is $TESTER_PASS).
    sshpass -p "$TESTER_PASS" ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
        -o ConnectTimeout=5 -o PreferredAuthentications=password -o PubkeyAuthentication=no \
        -p "$SSH_PORT" "tester@127.0.0.1" "$@"
}

cmd_install() {
    local iso="${1:?usage: make-vm.sh install <windows.iso>}"
    [ -f "$iso" ] || { echo "ISO not found: $iso" >&2; exit 1; }
    command -v mformat >/dev/null || { echo "mtools missing: dnf install mtools" >&2; exit 1; }
    mkdir -p "$VM_DIR"
    make_floppy
    if [ ! -f "$DISK" ]; then
        qemu-img create -f qcow2 "$DISK" 64G
    fi
    echo "Installing from $iso — watch at VNC 127.0.0.1:5905 (virt-viewer / tigervncviewer)."
    echo "Polling SSH for C:\\vm-ready.txt (up to 40 min)..."
    qemu_base \
        -drive "file=$iso,format=raw,if=ide,index=2,readonly=on" \
        -display vnc=127.0.0.1:5 \
        -boot order=d &
    local qemu_pid=$!
    local deadline=$((SECONDS + 2400))
    while [ $SECONDS -lt $deadline ]; do
        if ! kill -0 "$qemu_pid" 2>/dev/null; then
            echo "QEMU exited early — install failed (see VNC console)." >&2
            return 1
        fi
        if ssh_guest "type C:\vm-ready.txt" >/dev/null 2>&1; then
            echo "=== guest ready ==="
            ssh_guest "type C:\vm-ready.txt" || true
            echo "system_powerdown" | socat - "UNIX-CONNECT:$MON" >/dev/null 2>&1 || true
            wait "$qemu_pid" 2>/dev/null || true
            echo "Install complete. Boot it headless with: $0 run"
            return 0
        fi
        sleep 20
    done
    echo "Timed out waiting for guest readiness (setup may need a click in VNC)." >&2
    echo "QEMU still running (pid $qemu_pid). Stop it with: $0 stop" >&2
    return 1
}

cmd_run() {
    [ -f "$DISK" ] || { echo "no disk — run install first" >&2; exit 1; }
    [ -f "$FLOPPY" ] || make_floppy
    qemu_base -display none -daemonize
    echo "VM booted (pid $(cat "$PIDFILE" 2>/dev/null)). SSH: $0 ssh"
}

cmd_stop() {
    if [ -S "$MON" ]; then
        echo "system_powerdown" | socat - "UNIX-CONNECT:$MON" >/dev/null 2>&1 || true
    fi
    for _ in $(seq 1 30); do
        [ -f "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null || break
        sleep 2
    done
    if [ -f "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; then
        echo "still running; sending SIGTERM to $(cat "$PIDFILE")"
        kill "$(cat "$PIDFILE")" || true
    fi
    echo "stopped"
}

case "${1:-}" in
    install) cmd_install "${2:-}" ;;
    run) cmd_run ;;
    stop) cmd_stop ;;
    ssh) ssh_guest "${@:2}" ;;
    *) echo "usage: $0 {install <iso>|run|stop|ssh [cmd...]}" >&2; exit 2 ;;
esac
