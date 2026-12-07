import os
import socket
import subprocess
import sys
import time


def wait_for_db() -> None:
    host = os.environ.get("DB_HOST")
    if not host:
        return

    port = int(os.environ.get("DB_PORT", "5432"))
    print(f"Waiting for database at {host}:{port}...", flush=True)

    while True:
        try:
            with socket.create_connection((host, port), timeout=2):
                print("Database is ready.", flush=True)
                return
        except OSError:
            time.sleep(1)


def main() -> None:
    wait_for_db()

    # Uncomment if your entrypoint.sh previously ran migrations / collectstatic:
    # subprocess.run([sys.executable, "manage.py", "migrate", "--noinput"], check=True)
    # subprocess.run([sys.executable, "manage.py", "collectstatic", "--noinput"], check=True)

    if len(sys.argv) < 2:
        sys.exit("Error: No command passed to entrypoint.")

    # Replace current process with Gunicorn (keeps PID 1 for clean SIGTERM shutdown)
    os.execvp(sys.argv[1], sys.argv[1:])


if __name__ == "__main__":
    main()