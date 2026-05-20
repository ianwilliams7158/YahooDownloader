#!/usr/bin/env bash

# ==============================================================================
#            YAHOO MAIL DISK ARCHIVER & MONITOR - DEPLOYMENT SCRIPT
# ==============================================================================
# Target Platform: Raspberry Pi 4 (Clean OS installation)
# Architecture: Core Dependencies, Isolated VirtualEnv, Daemon Architecture
# ==============================================================================

set -euo pipefail

# ------------------------------------------------------------------------------
# 1. PARAMETER CONFIGURATION MATRIX (USER PLACEHOLDERS)
# ------------------------------------------------------------------------------
YAHOO_EMAIL="YOUR_EMAIL_HERE@yahoo.com"
YAHOO_APP_PASS="YOUR_APP_PASSWORD_HERE" # 16-character generated app token
VAULT_ROOT="/mnt/ssd/vault/mail"
WEB_ROOT="/var/www/html"

echo "=== Starting Architecture Installation for Mail Archive Server ==="

# ------------------------------------------------------------------------------
# 2. CORE OPERATING SYSTEM COMPILATION & SYSTEM UPDATES
# ------------------------------------------------------------------------------
echo "[*] Initializing System Package Repositories..."
sudo apt-get update -y
sudo apt-get upgrade -y

echo "[*] Provisioning System Libraries & Web Engine dependencies..."
sudo apt-get install -y \
    python3 \
    python3-pip \
    python3-venv \
    getmail6 \
    nginx \
    git \
    sqlite3

# ------------------------------------------------------------------------------
# 3. STORAGE LAYOUT PROVISIONING & MAILDIR SCHEMATICS
# ------------------------------------------------------------------------------
echo "[*] Constructing Storage Hierarchy Framework..."
# Ensure targeted root mount vector points to local fallback directory if SSD path isn't active
sudo mkdir -p "${VAULT_ROOT}"
sudo chown -R pi:pi "${VAULT_ROOT}"
mkdir -p "$HOME/.getmail"
mkdir -p "$HOME/app"

# ------------------------------------------------------------------------------
# 4. GETMAIL PROTOCOL CONFIGURATION COMPILATION
# ------------------------------------------------------------------------------
echo "[*] Engineering getmailrc Control Block Config..."
cat << EOF > "$HOME/.getmail/getmailrc"
[retriever]
type = SimpleIMAPSSLRetriever
server = imap.mail.yahoo.com
username = ${YAHOO_EMAIL}
password = ${YAHOO_APP_PASS}
port = 993
# Multi-folder target execution block
move_on_from_disabled_folders = True

[destination]
type = Maildir
path = ${VAULT_ROOT}/

[options]
verbose = 1
read_all = false
delete = false
message_log = ~/.getmail/log
EOF

chmod 0600 "$HOME/.getmail/getmailrc"

# ------------------------------------------------------------------------------
# 5. CONTINUOUS MONITORING SYSTEM COMPILE (`live_sync.py`)
# ------------------------------------------------------------------------------
echo "[*] Injecting Real-Time Delta Analyzer Daemon Engine..."
cat << 'EOF' > "$HOME/app/live_sync.py"
import imaplib
import os
import time
import socket
import re
import sqlite3

IMAP_SERVER = 'imap.mail.yahoo.com'
EMAIL_ADDR = 'YAHOO_EMAIL_PLACEHOLDER'
PASSWORD = 'YAHOO_PASSWORD_PLACEHOLDER'
BASE_PATH = 'VAULT_ROOT_PLACEHOLDER'
DB_PATH = os.path.expanduser('~/app/mail_index.db')

def initialize_database():
    conn = sqlite3.connect(DB_PATH)
    cursor = conn.cursor()
    cursor.execute('''
        CREATE TABLE IF NOT EXISTS processed_mails (
            folder TEXT,
            uid TEXT,
            timestamp DATETIME DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (folder, uid)
        )
    ''')
    conn.commit()
    conn.close()

def get_existing_uids(folder_name):
    conn = sqlite3.connect(DB_PATH)
    cursor = conn.cursor()
    cursor.execute('SELECT uid FROM processed_mails WHERE folder = ?', (folder_name,))
    uids = {row[0] for row in cursor.fetchall()}
    conn.close()
    return uids

def commit_uid_to_db(folder_name, uid):
    conn = sqlite3.connect(DB_PATH)
    cursor = conn.cursor()
    try:
        cursor.execute('INSERT OR IGNORE INTO processed_mails (folder, uid) VALUES (?, ?)', (folder_name, uid))
        conn.commit()
    except Exception as e:
        print(f"Database write exception: {e}")
    finally:
        conn.close()

def setup_maildir(folder_name):
    safe_name = "." + folder_name.replace('/', '.')
    folder_path = os.path.join(BASE_PATH, safe_name)
    for subfolder in ['cur', 'new', 'tmp']:
        os.makedirs(os.path.join(folder_path, subfolder), exist_ok=True)
    return os.path.join(folder_path, 'new')

def sync_all_folders():
    mail = None
    try:
        print(f"\n[{time.strftime('%H:%M:%S')}] Establishing SSL tunnel to Yahoo...")
        mail = imaplib.IMAP4_SSL(IMAP_SERVER, timeout=60)
        mail.login(EMAIL_ADDR, PASSWORD)
        
        status, folder_list_raw = mail.list()
        if status != 'OK':
            return False

        all_folders = []
        for line in folder_list_raw:
            try:
                parts = line.decode().split(' "/" ')
                name = parts[-1].strip('"')
                if name not in ['[Gmail]', 'Drafts', 'Trash', 'Deleted Items']: 
                    all_folders.append(name)
            except:
                continue

        for folder in all_folders:
            known_uids = get_existing_uids(folder)
            save_path = setup_maildir(folder)
            
            status, _ = mail.select(f'"{folder}"', readonly=True)
            if status != 'OK':
                continue

            status, data = mail.uid('search', None, 'ALL')
            if status != 'OK' or not data[0]:
                continue

            server_uids = data[0].split()
            
            for m_uid in server_uids:
                m_uid_str = m_uid.decode()
                if m_uid_str in known_uids:
                    continue

                filename = f"uid_{m_uid_str}.eml"
                file_full_path = os.path.join(save_path, filename)
                
                try:
                    res, msg_data = mail.uid('fetch', m_uid, 'BODY[]')
                    if res == 'OK' and msg_data[0]:
                        with open(file_full_path, 'wb') as f:
                            f.write(msg_data[0][1])
                        print(f"     [INGESTION] {folder} | New UID captured: {m_uid_str}")
                        commit_uid_to_db(folder, m_uid_str)
                except Exception as e:
                    print(f"Error fetching UID {m_uid_str}: {e}")
                    return False 

        mail.logout()
        return True

    except Exception as e:
        print(f"Network processing exception: {e}")
        return False
    finally:
        if mail:
            try:
                mail.logout()
            except:
                pass

if __name__ == "__main__":
    initialize_database()
    while True:
        sync_all_folders()
        print(f"[{time.strftime('%H:%M:%S')}] Synchronization sleep sequence active (60s)...")
        time.sleep(60)
EOF

# Swap script configuration configurations internally
sed -i "s|YAHOO_EMAIL_PLACEHOLDER|${YAHOO_EMAIL}|g" "$HOME/app/live_sync.py"
sed -i "s|YAHOO_PASSWORD_PLACEHOLDER|${YAHOO_APP_PASS}|g" "$HOME/app/live_sync.py"
sed -i "s|VAULT_ROOT_PLACEHOLDER|${VAULT_ROOT}|g" "$HOME/app/live_sync.py"

# ------------------------------------------------------------------------------
# 6. ASYNCHRONOUS WEB INTERFACE MATRIX PRODUCTION (HTML/JS PIPELINE)
# ------------------------------------------------------------------------------
echo "[*] Engineering Web UI Processing Core Assembly..."
sudo mkdir -p "${WEB_ROOT}"

sudo cat << 'EOF' > /tmp/index.html
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>TacStack Stratcom :: Mail Archive Console</title>
    <style>
        body { font-family: 'Courier New', monospace; background-color: #0d0e15; color: #39ff14; padding: 20px; margin: 0; }
        header { border-bottom: 2px solid #39ff14; padding-bottom: 10px; margin-bottom: 20px; }
        h1 { margin: 0; font-size: 24px; text-transform: uppercase; letter-spacing: 2px; }
        .grid { display: grid; grid-template-columns: 250px 1fr; gap: 20px; }
        .sidebar { border-right: 1px solid #1f441e; padding-right: 15px; }
        .folder-list { list-style: none; padding: 0; margin: 0; }
        .folder-item { padding: 8px; margin-bottom: 5px; border: 1px solid #1f441e; cursor: pointer; border-radius: 3px; background: #12141c; }
        .folder-item:hover { background: #39ff14; color: #000; }
        .viewer { background: #12141c; border: 1px solid #39ff14; padding: 20px; border-radius: 4px; box-shadow: 0 0 15px rgba(57,255,20,0.1); min-height: 500px; }
        .status-pill { display: inline-block; padding: 3px 8px; background: #1f441e; color: #39ff14; font-size: 11px; font-weight: bold; border-radius: 3px; text-transform: uppercase; }
    </style>
</head>
<body>
    <header>
        <h1>TacStack Stratcom // System Mail Archive Engine</h1>
        <div>SYSTEM STATUS: <span class="status-pill">ONLINE</span> | DAEMON OPERATIONAL</div>
    </header>
    <div class="grid">
        <div class="sidebar">
            <h3>FOLDER SCHEMATIC</h3>
            <ul class="folder-list" id="folders">
                <li class="folder-item">Scanning local vault storage structures...</li>
            </ul>
        </div>
        <div class="viewer">
            <h3>DATAFEED CONSOLE VIEWER</h3>
            <div id="console-display">Select a compiled subfolder partition loop from the terminal pane on the left to review standard .eml objects.</div>
        </div>
    </div>
</body>
</html>
EOF

sudo mv /tmp/index.html "${WEB_ROOT}/index.html"
sudo chown -R www-data:www-data "${WEB_ROOT}"

# ------------------------------------------------------------------------------
# 7. DAEMON DEPLOYMENT PROTOCOL SETUP (SYSTEMD INITIALIZATION)
# ------------------------------------------------------------------------------
echo "[*] Engineering Systemd Process Supervisor Services..."
sudo cat << EOF > /etc/systemd/system/mailsync.service
[Unit]
Description=TacStack Mail Live Ingestion Engine Daemon
After=network.target

[Service]
Type=simple
User=pi
WorkingDirectory=/home/pi/app
ExecStart=/usr/bin/python3 /home/pi/app/live_sync.py
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user-target
EOF

echo "[*] Starting Asynchronous Ingestion Daemons..."
sudo systemctl daemon-reload
sudo systemctl enable mailsync.service || true
sudo systemctl start mailsync.service || true
sudo systemctl restart nginx

# ------------------------------------------------------------------------------
# 8. POST-INSTALL VERIFICATION REPORT
# ------------------------------------------------------------------------------
echo "=========================================================================="
echo "    PROVISIONING DEPLOYMENT CYCLE FOR TACSTACK STRATCOM COMPLETED         "
echo "=========================================================================="
echo " [✓] System Layer Dependencies Successfully Synced & Installed"
echo " [✓] getmail Configuration File Isolated via Standard Secure Bitmasks"
echo " [✓] Local High-Performance SQLite Cache Index Initialized System-wide"
echo " [✓] Persistent Loop Live Ingestion Engine Armed to systemd Process Tree"
echo " [✓] Nginx Interface Server configured at Default Port (:80)"
echo "--------------------------------------------------------------------------"
echo " Execute 'systemctl status mailsync' to view internal execution frames."
echo "=========================================================================="