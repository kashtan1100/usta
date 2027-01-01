"""Делает гудок и мелодию звонка в assets/sounds: python tool/call_sounds.py"""
import math
import struct
import wave
from pathlib import Path

RATE = 22050
FOLDER = Path(__file__).parent.parent / 'assets' / 'sounds'


def save(name, samples):
    with wave.open(str(FOLDER / name), 'wb') as file:
        file.setnchannels(1)
        file.setsampwidth(2)
        file.setframerate(RATE)
        file.writeframes(b''.join(
            struct.pack('<h', int(max(-1, min(1, x)) * 32767))
            for x in samples))


# Гудок, как в телефонной сети: 425 Гц, секунда звука и четыре тишины.
ringback = []
for i in range(RATE * 5):
    t = i / RATE
    volume = min(1, t / .02, max(0, (1 - t) / .02)) if t < 1 else 0
    ringback.append(.22 * volume * math.sin(2 * math.pi * 425 * t))
save('ringback.wav', ringback)

# Мелодия: две мягкие фразы по четыре ноты, потом пауза.
ringtone = [0.0] * (RATE * 3)


def note(at, pitch, length=.55):
    for i in range(int(length * RATE)):
        t = i / RATE
        volume = (min(1, t / .008) * math.exp(-6 * t)
                  * min(1, (length - t) / .03))
        ringtone[int(at * RATE) + i] += .34 * volume * (
            math.sin(2 * math.pi * pitch * t)
            + .35 * math.sin(4 * math.pi * pitch * t)
            + .12 * math.sin(6 * math.pi * pitch * t))


for k, pitch in enumerate([659.25, 783.99, 987.77, 783.99]):
    note(k * .17, pitch)
for k, pitch in enumerate([659.25, 783.99, 987.77, 1174.66]):
    note(.95 + k * .17, pitch)
save('ringtone.wav', ringtone)
