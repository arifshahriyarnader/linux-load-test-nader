set -uo pipefail

if [ -z "${SVC_NAME:-}" ]; then
  echo "ERROR: SVC_NAME is not set. Run: export SVC_NAME=bgdsvc_nader"
  exit 1
fi

MNT="/mnt/${SVC_NAME}_tmp"

echo "== 1. Kill running processes =="
sudo pkill -u "$SVC_NAME" 2>/dev/null || true

echo "== 2. Remove automation =="
sudo crontab -r -u "$SVC_NAME" 2>/dev/null || true
sudo rm -f "/etc/logrotate.d/$SVC_NAME"
sudo rm -f "/usr/local/bin/${SVC_NAME}_monitor.sh"
sudo rm -f "/usr/local/bin/${SVC_NAME}_cleanup_old_files.sh"

echo "== 3. Unmount storage =="
if mountpoint -q "$MNT"; then
  sudo umount "$MNT"
fi
sudo rmdir "$MNT" 2>/dev/null || true

echo "== 4. Remove logs =="
sudo rm -rf "/var/log/$SVC_NAME"

echo "== 5. Remove the identity =="
if id "$SVC_NAME" &>/dev/null; then
  sudo userdel -r "$SVC_NAME"
fi

echo "== Verification =="
id "$SVC_NAME" 2>&1 || echo "[OK] user gone"
mount | grep "$SVC_NAME" || echo "[OK] no mount"
ps -u "$SVC_NAME" 2>&1 || echo "[OK] no processes"

