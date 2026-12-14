# wscanfd-jetson

Waveshare **USB-CAN-FD**(비-B 모델, USB ID `04d8:0053`, CAN FD 채널 2개)를 Linux **SocketCAN**(`canX`)으로 쓰기 위한 드라이버 소스와 설치 스크립트입니다.
설치 스크립트 한 번으로 빌드, 모듈 설치, 부팅 시 자동 로드, 두 채널의 비트레이트 설정과 UP까지 처리합니다.

*Driver and one-script installer for the Waveshare USB-CAN-FD (non-B, `04d8:0053`, 2 channels) as SocketCAN,
including automatic module loading at boot and per-driver bitrate setup of both channels.*

## 출처와 라이선스 / Origin and license

- 드라이버 `kernel/wscanfd.c`의 원본은 **[harvie256/waveshare-usb-can-fd-linux](https://github.com/harvie256/waveshare-usb-can-fd-linux)** 입니다.
  이 저장소는 그 저장소의 fork가 아니라, 원본 소스를 가져와 수정한 별도 저장소입니다.
- 라이선스는 원본과 같은 **GPL-2.0** 입니다(`LICENSE`, 소스의 `SPDX-License-Identifier: GPL-2.0`).
- 원본에서 바뀐 점은 `patches/`에 diff로 들어 있습니다.
  1. `patches/0001-compat-older-than-6.12-6.13-6.15.patch`: 원본이 요구하는 최신 커널 API(`linux/unaligned.h`,
     `can_priv.fd`, `hrtimer_setup()`, `us_to_ktime()`)를 이전 커널에서도 쓸 수 있게 하는 호환 처리.
  2. `patches/0002-compat-linux-5.15.patch`: Linux 5.15 커널 헤더에 없는 CAN 보조 함수 4개
     (`can_is_can_skb()`, `can_skb_get_data_len()`, `can_frame_bits()`, `can_dev_dropped_skb()`)를
     이후 커널(6.x)의 정의 그대로 추가한 호환 처리. 커널 6.1 이상에서는 이 부분이 컴파일되지 않고 커널 정의를 씁니다.
- 원본 저장소의 자세한 설명(프로토콜, 펌웨어 특성, 제한 사항)은 원본 README와 문서를 참고하세요.

## 시험한 환경 / Tested setup

| 항목 | 내용 |
|---|---|
| 보드 | NVIDIA Jetson Orin Nano |
| JetPack / L4T | JetPack 6, L4T R36.4.3 |
| 커널 | `5.15.148-tegra` (aarch64) |
| OS | Ubuntu 22.04 |
| 어댑터 | Waveshare USB-CAN-FD, `lsusb`: `04d8:0053`, 드라이버 로그 hw 2.00 / fw 2.13 |
| 결과 | `wscanfd` 로드 후 채널 2개가 `can1`, `can2`로 생성됨(기존 내장 `mttcan`이 `can0`). 1 Mbit/s / 데이터 5 Mbit/s CAN FD 설정 후 두 채널 UP |

- 인터페이스 이름은 고정이 아닙니다. 다른 CAN 장치가 있으면 번호가 달라질 수 있어서, 설정 스크립트는 이름이 아니라 **드라이버 이름 `wscanfd`** 로 인터페이스를 찾습니다.
- x86 Ubuntu (커널 6.8): 같은 드라이버 소스가 x86_64 커널 6.8에서도 빌드·동작한 적이 있습니다. 이 저장소의 `install.sh`는 x86에서 따로 시험하지 않았습니다.
  커널 6.1 이상에서는 `0002` 호환 코드가 자동으로 빠집니다.

## 설치 / Install

```sh
git clone https://github.com/abraxas4/wscanfd-jetson.git
cd wscanfd-jetson
make -C kernel          # (선택) sudo 없이 빌드만 확인
sudo ./install.sh
```

필요한 패키지: `build-essential`, 커널 헤더(Jetson: `nvidia-l4t-kernel-headers`, 일반 Ubuntu: `linux-headers-$(uname -r)`), 확인용 `can-utils`.

`install.sh`가 하는 일:

1. 커널 헤더(`/lib/modules/$(uname -r)/build`)와 `make`, `gcc`가 있는지 확인합니다.
2. 커널을 빌드한 gcc의 주 버전이 설치돼 있으면 그 gcc로 빌드합니다(예: Jetson은 gcc-11).
3. `kernel/wscanfd.ko`를 빌드하고 vermagic이 현재 커널과 같은지 확인합니다.
4. 모듈을 `/lib/modules/$(uname -r)/updates/wscanfd.ko`에 설치하고 `depmod -a`를 실행합니다.
5. `/etc/modules-load.d/wscanfd.conf`를 만들어 부팅 때 `wscanfd`를 로드합니다.
   (어댑터가 꽂혀 있으면 커널이 USB ID alias로도 자동 로드합니다.)
6. 다음 파일을 설치합니다.
   - `/usr/lib/wscanfd/wscanfd-up`: 드라이버가 `wscanfd`인 인터페이스만 골라 설정하는 스크립트
   - `/etc/default/wscanfd-up`: 비트레이트 설정
   - `/etc/udev/rules.d/80-wscanfd-up.rules`: `wscanfd` 인터페이스가 생기면 systemd 유닛 실행
   - `/etc/systemd/system/wscanfd-up@.service`
7. 모듈을 지금 로드합니다(`--no-load`로 생략). 지금 떠 있는 인터페이스의 설정은 바꾸지 않습니다.
   `--up-now`를 주면 `wscanfd` 인터페이스를 지금 바로 설정하고 UP 합니다(사용 중이면 잠깐 DOWN 됩니다).
   다른 드라이버의 CAN 인터페이스(예: 내장 `mttcan`)는 건드리지 않습니다.

옵션: `--up-now`, `--no-load`, `--help`.

## 비트레이트 바꾸기 / Changing the bitrate

`/etc/default/wscanfd-up`:

```sh
WSCANFD_CAN_OPTIONS="bitrate 1000000 sample-point 0.8 dbitrate 5000000 dsample-point 0.75 fd on"
WSCANFD_UP=yes
WSCANFD_TXQUEUELEN=
```

기본값은 위 시험 환경에서 쓴 값입니다(1 Mbit/s, sample point 0.8, 데이터 5 Mbit/s, data sample point 0.75, CAN FD).
classic CAN만 쓰려면 예: `WSCANFD_CAN_OPTIONS="bitrate 500000"`.
수정한 뒤 어댑터를 다시 꽂거나 재부팅하거나, `sudo /usr/lib/wscanfd/wscanfd-up --all`을 실행하면 적용됩니다.

## 확인 / Check

```sh
lsmod | grep wscanfd
ip -details -br link | grep can
journalctl -t wscanfd-up -b      # 설정 스크립트 로그 (인터페이스별 성공/실패와 이유)
sudo dmesg | grep -i wscanfd
candump -tz any
```

## 제거 / Uninstall

```sh
sudo ./uninstall.sh
```

설치한 모듈, 자동 로드 설정, udev 규칙, systemd 유닛, 설정 스크립트를 지우고 가능하면 모듈을 내립니다.
`/etc/default/wscanfd-up`은 남겨 둡니다. `--keep-loaded`를 주면 모듈을 내리지 않습니다.

## 참고 / Notes

- 커널이 업데이트되면 새 커널용으로 `sudo ./install.sh`를 다시 실행해야 합니다(DKMS 미사용).
  `kernel/dkms.conf`는 원본의 DKMS 설정이며 참고용입니다.
- 이 드라이버의 제한 사항(버스 오류/상태 보고 없음 등)은 원본 저장소 README를 참고하세요.
- Secure Boot가 켜진 x86 PC에서는 서명되지 않은 모듈이 거부될 수 있습니다.

## Files

| 경로 | 설명 |
|---|---|
| `kernel/wscanfd.c` | 드라이버 소스 (원본 + 호환 수정 2개) |
| `kernel/Makefile`, `kernel/dkms.conf` | 빌드 파일 |
| `patches/` | 원본 대비 수정 diff |
| `install.sh`, `uninstall.sh` | 설치 / 제거 |
| `scripts/wscanfd-up` | 드라이버 이름으로 인터페이스를 찾아 설정 |
| `config/wscanfd-up.conf` | `/etc/default/wscanfd-up` 기본값 |
| `udev/80-wscanfd-up.rules` | udev 규칙 |
| `systemd/wscanfd-up@.service` | systemd 유닛 |
| `LICENSE` | GPL-2.0 |
