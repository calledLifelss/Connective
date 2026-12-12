#!/usr/bin/env bash
# make-vm.sh — build and boot a local Windows VM for bare-metal
# Connective testing (tests/windows-e2e.ps1 runs inside it).
#
#   ./scripts/vm/make-vm.sh install <windows.iso>   # unattended install, then shutdown
#   ./scripts/vm/make-vm.sh run                     # boot headless (SSH on 2222)
#   ./scripts/vm/make-vm.sh stop                    # ACPI shutdown
#   ./scripts/vm/make-vm.sh ssh                     # ssh into the guest
#
# UEFI boot (OVMF pflash) from a FAT32 USB stick built from the ISO
# contents + autounattend.xml. (This Lite repack's El Torito UEFI
# entry declares a bogus load size — OVMF times out loading it — so
# CD boot is unusable; USB fallback \EFI\BOOT\BOOTX64.EFI works.)
# Disk is left to setup's GPT auto-layout (no DiskConfiguration).
# Tiny/Lite images bypass the TPM check themselves; if swtpm is
# present it is started and attached so stock Win11 eval ISOs pass
# the hardware check too.
#
# Requirements: qemu-kvm, qemu-img, 7z (p7zip), dosfstools (mkfs.vfat),
# mtools (mcopy), openssh client, sshpass, socat, edk2-ovmf.
#
# Guest: user `tester`, password from $TESTER_PASS or a per-VM
# generated secret stored 0600 in $VM_DIR/tester-pass (NEVER a
# hardcoded/shared default — this VM is throwaway, delete
# ~/vm-win10 when done). Autologon uses that same per-VM secret.
# Networking: QEMU user-mode NAT. Guest egress works (needed for TUN
# traffic tests); SSH is forwarded to 127.0.0.1:2222 ONLY (loopback
# hostfwd — never a LAN-facing port).
set -euo pipefail

VM_DIR="${VM_DIR:-$HOME/vm-win10}"
DISK="$VM_DIR/disk.qcow2"
STICK="$VM_DIR/stick.img"
MEDIA_DIR="$VM_DIR/media"
MON="$VM_DIR/monitor.sock"
PIDFILE="$VM_DIR/qemu.pid"
OVMF_CODE="${OVMF_CODE:-/usr/share/OVMF/OVMF_CODE.fd}"
OVMF_VARS_TEMPLATE="${OVMF_VARS_TEMPLATE:-/usr/share/OVMF/OVMF_VARS.fd}"
OVMF_VARS="$VM_DIR/OVMF_VARS.fd"
# Per-VM generated password (0600 file), unless the caller pins one.
# The previous hardcoded default made every VM's admin password
# publicly known.
if [ -z "${TESTER_PASS:-}" ]; then
    mkdir -p "$VM_DIR"
    PASSFILE="$VM_DIR/tester-pass"
    if [ -f "$PASSFILE" ]; then
        TESTER_PASS="$(cat "$PASSFILE")"
    else
        TESTER_PASS="Aa1!$(head -c 18 /dev/urandom | base64 | tr -cd 'A-Za-z0-9')"
        printf '%s' "$TESTER_PASS" > "$PASSFILE"
        chmod 600 "$PASSFILE"
    fi
fi
export TESTER_PASS
RAM="${VM_RAM:-6144}"
SMP="${VM_SMP:-4}"
SSH_PORT="${VM_SSH_PORT:-2222}"
TPM_SOCK="$VM_DIR/tpm.sock"
TPM_CTRL="$VM_DIR/tpmctrl.sock"
TPM_STATE="$VM_DIR/tpmstate"
TPM_PIDFILE="$VM_DIR/swtpm.pid"

ensure_vars() {
    mkdir -p "$VM_DIR"
    if [ ! -f "$OVMF_VARS" ]; then
        cp "$OVMF_VARS_TEMPLATE" "$OVMF_VARS"
    fi
}

start_tpm() {
    # Optional: attach an emulated TPM 2.0 when swtpm is available.
    # Lite/Tiny images bypass the check anyway; stock Win11 needs it.
    if [ -S "$TPM_SOCK" ]; then return 0; fi
    command -v swtpm >/dev/null || return 1
    mkdir -p "$TPM_STATE"
    swtpm socket --tpmstate dir="$TPM_STATE" \
        --server type=unixio,path="$TPM_SOCK" \
        --ctrl type=unixio,path="$TPM_CTRL" \
        --tpm2 --daemon --pidfile "$TPM_PIDFILE" 2>/dev/null || return 1
    sleep 1
    [ -S "$TPM_SOCK" ]
}

qemu_base() {
    ensure_vars
    local args=(
        -machine q35
        -accel kvm
        -cpu host
        -m "$RAM" -smp "$SMP"
        -drive "file=$DISK,format=qcow2,if=ide,index=0"
        -drive "if=pflash,format=raw,readonly=on,file=$OVMF_CODE"
        -drive "if=pflash,format=raw,file=$OVMF_VARS"
        -nic "user,hostfwd=tcp:127.0.0.1:${SSH_PORT}-:22"
        -usb -device usb-tablet
        -monitor "unix:$MON,server,nowait"
        -pidfile "$PIDFILE"
    )
    if start_tpm; then
        args+=( -chardev "socket,id=chrtpm,path=$TPM_SOCK"
                -tpmdev "emulator,id=tpm0,chardev=chrtpm"
                -device "tpm-tis,tpmdev=tpm0" )
    fi
    # Forward caller args (install media, -display, -daemonize...).
    # This was missing: every script launch silently ran without
    # its install media attached.
    args+=("$@")
    qemu-system-x86_64 "${args[@]}"
}

make_answer() {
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
              <Order>1</Order><Type>EFI</Type><Size>100</Size>
            </CreatePartition>
            <CreatePartition wcm:action="add" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State">
              <Order>2</Order><Type>MSR</Type><Size>16</Size>
            </CreatePartition>
            <CreatePartition wcm:action="add" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State">
              <Order>3</Order><Type>Primary</Type><Extend>true</Extend>
            </CreatePartition>
          </CreatePartitions>
          <ModifyPartitions>
            <ModifyPartition wcm:action="add" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State">
              <Order>1</Order><PartitionID>1</PartitionID><Label>System</Label><Format>FAT32</Format>
            </ModifyPartition>
            <ModifyPartition wcm:action="add" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State">
              <Order>2</Order><PartitionID>3</PartitionID><Label>Windows</Label><Format>NTFS</Format><Letter>C</Letter>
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
        <ProductKey><Key>VK7JG-NPHTM-C97JM-9MPGT-3V66T</Key><WillShowUI>OnError</WillShowUI></ProductKey>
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
          <Description>Admins get no UAC consent prompt in the VM (token already elevated; prompt UI is stock Windows, not app code)</Description>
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
          <Description>Silence content-delivery nags irrelevant to tests</Description>
          <CommandLine>reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" /v SubscribedContent-338393Enabled /t REG_DWORD /d 0 /f</CommandLine>
        </SynchronousCommand>
      </FirstLogonCommands>
    </component>
  </settings>
</unattend>
EOF
    echo "$xml"
}

build_stick() {
    local iso="$1" xml="$2"
    command -v 7z >/dev/null || { echo "7z missing: dnf install p7zip" >&2; exit 1; }
    command -v mkfs.vfat >/dev/null || { echo "mkfs.vfat missing: dnf install dosfstools" >&2; exit 1; }
    # Rebuild only when the stick is missing or the ISO is newer.
    if [ -f "$STICK" ] && [ "$STICK" -nt "$iso" ]; then
        echo "$STICK"
        return 0
    fi
    rm -rf "$MEDIA_DIR"
    mkdir -p "$MEDIA_DIR"
    7z x -y -o"$MEDIA_DIR" "$iso" >/dev/null 2>&1 || { echo "7z ISO extract failed: $iso" >&2; exit 1; }
    [ -f "$MEDIA_DIR/efi/boot/bootx64.efi" ] || { echo "media lacks efi/boot/bootx64.efi — not a UEFI Windows ISO?" >&2; exit 1; }
    local size
    size=$(du -sm "$MEDIA_DIR" | cut -f1)
    local stick_mb=$((size + 512))
    rm -f "$STICK"
    truncate -s "${stick_mb}M" "$STICK"
    mkfs.vfat -F 32 -n CONNECTIVE "$STICK" >/dev/null
    mcopy -s -i "$STICK" "$MEDIA_DIR"/* :: || { echo "mcopy media failed" >&2; exit 1; }
    mcopy -i "$STICK" "$xml" ::autounattend.xml
    echo "$STICK"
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
    [ -f "$OVMF_CODE" ] || { echo "OVMF_CODE not found at $OVMF_CODE (dnf install edk2-ovmf)" >&2; exit 1; }
    mkdir -p "$VM_DIR"
    local xml stick
    xml="$(make_answer)"
    stick="$(build_stick "$iso" "$xml")"
    echo "install stick: $stick (tester password in $VM_DIR/tester-pass, 0600)"
    if [ ! -f "$DISK" ]; then
        qemu-img create -f qcow2 "$DISK" 64G
    fi
    echo "Installing (UEFI) from USB stick — watch at VNC 127.0.0.1:5905 (virt-viewer / tigervncviewer)."
    echo "Polling SSH for C:\\vm-ready.txt (up to 40 min)..."
    qemu_base \
        -drive "if=none,id=stick,format=raw,file=$stick" \
        -device "usb-storage,drive=stick,removable=true" \
        -display vnc=127.0.0.1:5 &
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
