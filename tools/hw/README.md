# Hardware jobs: build here, flash on nucbox3

The build machine makes the image; nucbox3 (the boards, the Debug Probe, the
uhubctl hub) flashes it and captures the console. Transport is rsync over
SSH (Tailscale); a short message to the board session says which job.

## A job: `~/hw-jobs/<id>/` on nucbox3

| file | written by | what |
|---|---|---|
| `image.bin`, `image.elf` | `hw-send.sh` | the flashable image and its ELF |
| `job.json` | `hw-send.sh` | board, load address, console baud, timeout, provenance (spinel and spinel-mote commits, recipe, size line) |
| `expected.txt` | `hw-send.sh` | the console output the run must print (CRuby's, or the qemu run's) |
| `SHA256SUMS` | `hw-send.sh` | every file above |
| `result.json`, `serial.log`, `flash.log` | `hw-run.sh` | the outcome |

`job.json` is data: `hw-run.sh` picks the flash sequence from its own table by
`board`, never from a command in the job, and refuses a job whose files do
not match `SHA256SUMS`.

## Boards `hw-run.sh` knows

| `board` | flash | console |
|---|---|---|
| `bluepill` | uhubctl power cycle on hub port 1-3.1 / 2-3.1, wait for the Maple DFU device `1eaf:0003`, `dfu-util -d 1eaf:0003 -a 2 -D image.bin -R` (0x08002000, the bootloader stays) | the Debug Probe UART, 115200 8N1 |

Console ports live in `~/hw-jobs/ports.conf` on nucbox3 (`<board> <device>`,
prefer `/dev/serial/by-id/...` or `/dev/serial/by-path/...`), written once by
whoever knows the wiring.

## Flow

1. Here: `tools/hw/hw-send.sh <id> <board> <image.elf> <expected.txt>`.
2. Message the board session: `hw job <id> ready in ~/hw-jobs/<id>`.
3. nucbox3: `tools/hw/hw-run.sh ~/hw-jobs/<id>`, then reply `hw job <id> done`.
4. Here: `tools/hw/hw-fetch.sh <id>` shows `result.json` and the diff.

If nucbox3 is offline, the same directory can go up as a prerelease asset
on tomash/spinel-mote (fallback; the files are then public).
