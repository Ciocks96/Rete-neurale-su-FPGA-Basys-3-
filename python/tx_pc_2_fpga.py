""" Passa una singola immagine della sezione dei test alla FPGA tramite uart e la visualizza sul display a 7 segmenti per 
verificare che la rete sia stata caricata correttamente e che la predizione sia corretta.
per cambiare l'immagine basta cambiare il numero di immagine (fino a 450).
 """
import csv
from itertools import islice
import serial

numero_immagine = 448
porta = "COM4"

with open("pixel_fpga.csv", newline="", encoding="utf-8") as file:
    riga = next(islice(csv.reader(file), numero_immagine - 1, None), None)

if riga is None:
    raise ValueError("Numero di immagine fuori dal CSV")

pixel = [int(valore) for valore in riga]
if len(pixel) != 64 or any(not 0 <= valore <= 15 for valore in pixel):
    raise ValueError("La riga deve contenere 64 pixel da 0 a 15")

pacchetto = bytes([0x80, *pixel])

with serial.Serial(porta, baudrate=9600, bytesize=8,
                   parity="N", stopbits=1, write_timeout=1) as uart:
    uart.write(pacchetto)
    uart.flush()