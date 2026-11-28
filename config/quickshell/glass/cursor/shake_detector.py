#!/usr/bin/env python3
import os
import sys
import time
import socket
import json
import glob

def get_socket_path():
    sig = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")
    xdg_runtime = os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")
    if sig:
        p = os.path.join(xdg_runtime, "hypr", sig, ".socket.sock")
        if os.path.exists(p):
            return p
    # Fallback: search for any .socket.sock in hypr dir
    pattern = os.path.join(xdg_runtime, "hypr", "*", ".socket.sock")
    matches = glob.glob(pattern)
    if matches:
        return matches[0]
    return None

def main():
    sock_path = get_socket_path()
    if not sock_path:
        # Retry finding socket
        for _ in range(10):
            time.sleep(1)
            sock_path = get_socket_path()
            if sock_path:
                break
    if not sock_path:
        sys.stderr.write("shake_detector: Hyprland socket not found\n")
        sys.exit(1)

    # Rolling samples: (time, x, y)
    samples = []
    shaking = False
    last_shake_time = 0

    while True:
        try:
            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
                s.connect(sock_path)
                s.sendall(b"j/cursorpos")
                data = s.recv(256)
                if not data:
                    time.sleep(0.05)
                    continue

                # Fast extract x and y
                # format is usually: \n{\n    "x": 123,\n    "y": 456\n}\n
                txt = data.decode("ascii", errors="ignore")
                pos_x, pos_y = None, None
                for line in txt.splitlines():
                    line = line.strip()
                    if line.startswith('"x":'):
                        pos_x = int(line.split(":")[1].replace(",", "").strip())
                    elif line.startswith('"y":'):
                        pos_y = int(line.split(":")[1].replace(",", "").strip())

                if pos_x is None or pos_y is None:
                    time.sleep(0.025)
                    continue

                now = time.time()
                samples.append((now, pos_x, pos_y))

                # Keep window of ~350ms
                samples = [sm for sm in samples if now - sm[0] <= 0.35]

                # Check for direction reversals
                if len(samples) >= 4:
                    dx_list = []
                    for i in range(1, len(samples)):
                        dx = samples[i][1] - samples[i-1][1]
                        if abs(dx) > 15: # minimum displacement threshold per step
                            dx_list.append(dx)

                    # Count sign changes
                    reversals = 0
                    total_dist = 0
                    for i in range(1, len(dx_list)):
                        total_dist += abs(dx_list[i])
                        if (dx_list[i] > 0 and dx_list[i-1] < 0) or (dx_list[i] < 0 and dx_list[i-1] > 0):
                            reversals += 1

                    if reversals >= 3 and total_dist > 140:
                        shaking = True
                        last_shake_time = now
                        sys.stdout.write(f"SHAKE {pos_x} {pos_y}\n")
                        sys.stdout.flush()
                    elif shaking:
                        if now - last_shake_time < 0.4:
                            sys.stdout.write(f"MOVE {pos_x} {pos_y}\n")
                            sys.stdout.flush()
                        else:
                            shaking = False
                            sys.stdout.write(f"STOP\n")
                            sys.stdout.flush()

        except Exception as e:
            time.sleep(0.1)

        time.sleep(0.025) # 40 Hz sampling

if __name__ == "__main__":
    main()
