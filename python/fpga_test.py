"""Test per verificare il corretto funzionamento della trasmissione tra pc e FPGA e del display a 7 segmenti
"""
import sys
import time
import numpy as np
import serial
from serial.tools import list_ports

import modello
from modello import N_NASCOSTI, PIXEL_MAX, addestra_rete, carica_dati

predici_intero = getattr(modello, "predici_intero", None)
quantizza_rete = getattr(modello, "quantizza_rete", None)

if predici_intero is None or quantizza_rete is None:
    try:
        from quantizza import predici_intero, quantizza_rete
    except ImportError:
        pass

# === parametri seriali ===
BAUD_RATE = 9600
BYTE_SINCRONISMO = 0x80
PAUSA_FRAME_S = 0.08  # 65 byte @ 9600 baud richiedono ~67.7 ms


def trova_porta_basys3():
    """Rileva automaticamente la porta seriale della Basys 3."""
    porte = list(list_ports.comports())
    for p in porte:
        desc = (p.description or "").lower()
        if any(k in desc for k in ("digilent", "ftdi", "usb serial", "uart")):
            return p.device
    if len(porte) == 1:
        return porte[0].device
    if not porte:
        raise RuntimeError("nessuna porta seriale trovata: controlla il cavo USB della Basys 3")
    elenco = "\n".join(f"  - {p.device}: {p.description}" for p in porte)
    raise RuntimeError(f"piu porte seriali rilevate, specifica la porta da riga di comando:\n{elenco}")


def prepara_pacchetto(immagine):
    """Converte un'immagine 8x8 nel frame [0x80] + 64 pixel saturati in 0..15."""
    pixel = np.clip(np.rint(immagine).astype(np.uint8).flatten(), 0, PIXEL_MAX)
    assert len(pixel) == 64, "l'immagine deve contenere esattamente 64 pixel"
    pacchetto = bytes([BYTE_SINCRONISMO] + [int(p) & 0x0F for p in pixel])
    return pacchetto, pixel


def mostra_ascii(pixel):
    """Stampa a terminale la griglia 8x8 con caratteri proporzionali all'intensita."""
    scala = " .:-=+*#%@"
    griglia = pixel.reshape(8, 8)
    for riga in griglia:
        caratteri = "".join(scala[int(val * (len(scala) - 1) / PIXEL_MAX)] * 2 for val in riga)
        print(f"  |{caratteri}|")


def invia_immagine(ser, immagine):
    """Invia un frame completo (1 byte di sincronismo + 64 pixel) sulla seriale."""
    pacchetto, pixel = prepara_pacchetto(immagine)
    ser.write(pacchetto)
    ser.flush()
    return pixel


def calcola_attesa_fpga(rete_q, immagine):
    """Restituisce la cifra prevista dal modello intero (o None se non disponibile)."""
    if rete_q is None or predici_intero is None:
        return None
    q = rete_q[0] if isinstance(rete_q, tuple) else rete_q
    batch = np.asarray(immagine).reshape(1, -1)
    risultato = predici_intero(q, batch)
    cifre = risultato[0] if isinstance(risultato, tuple) else risultato
    return int(np.asarray(cifre).reshape(-1)[0])


def test_cifre(ser, X, y, rete_q=None):
    """Invia un campione pulito per ciascuna cifra 0..9 verificando display e LED."""
    print("\n=== Test 1: copertura delle cifre 0..9 ===")
    print("verifica che display a 7 segmenti e led[3:0] corrispondano all'attesa FPGA")

    for cifra in range(10):
        candidati = np.where(y == cifra)[0]
        idx = candidati[0]
        for c in candidati:
            pred = calcola_attesa_fpga(rete_q, X[c])
            if pred is None or pred == cifra:
                idx = c
                break

        pixel = invia_immagine(ser, X[idx])
        attesa = calcola_attesa_fpga(rete_q, X[idx])
        attesa_str = str(attesa) if attesa is not None else str(cifra)
        print(
            f"\netichetta   : {cifra} | attesa FPGA : {attesa_str} "
            f"(led[3:0] = {int(attesa_str):04b}) [indice={idx}]"
        )
        mostra_ascii(pixel)
        input("premi INVIO per la cifra successiva...")


def test_consecutive(ser, X, y, rete_q=None, n_immagini=50):
    """Invia una raffica continua di immagini per stressare uart_rx e frame_rx."""
    print(f"\n=== Test 2: raffica continua di {n_immagini} immagini ===")
    print("osserva led[15] (lampeggio ricezione) e l'aggiornamento rapido del display")

    t_inizio = time.perf_counter()
    for i in range(n_immagini):
        invia_immagine(ser, X[i])
        time.sleep(PAUSA_FRAME_S)

    durata = time.perf_counter() - t_inizio
    ultima = n_immagini - 1
    attesa = calcola_attesa_fpga(rete_q, X[ultima])
    attesa_str = str(attesa) if attesa is not None else str(y[ultima])
    print(f"inviate {n_immagini} immagini in {durata:.2f} s ({n_immagini / durata:.1f} img/s)")
    print(f"ultima immagine -> etichetta: {y[ultima]} | attesa FPGA: {attesa_str}")


def test_bordo(ser, rete_q=None):
    """Invia immagini limite (tutti zeri e tutti 15) per verificare assenza di blocchi."""
    print("\n=== Test 3: casi limite (tutti 0 e tutti 15) ===")

    for nome, valore in [("tutti zeri (0x00)", 0), ("tutti massimi (0x0F)", PIXEL_MAX)]:
        img = np.full(64, valore, dtype=np.uint8)
        invia_immagine(ser, img)
        attesa = calcola_attesa_fpga(rete_q, img)
        attesa_str = f" | attesa FPGA: {attesa}" if attesa is not None else ""
        print(f"inviato pattern {nome}{attesa_str}")
        time.sleep(0.5)
        input("controlla che led[15] sia spento e premi INVIO...")


def test_risincronizzazione(ser, X, y, rete_q=None):
    """Invia byte spurii senza 0x80 seguiti da un frame valido per testare frame_rx."""
    print("\n=== Test 4: risincronizzazione dopo byte spurii ===")

    rumore = bytes([0x01, 0x05, 0x0F, 0x00, 0x0A, 0x03])
    ser.write(rumore)
    ser.flush()
    time.sleep(0.05)

    idx = 0
    invia_immagine(ser, X[idx])
    attesa = calcola_attesa_fpga(rete_q, X[idx])
    attesa_str = str(attesa) if attesa is not None else str(y[idx])
    print(f"inviati 6 byte spurii + frame valido -> etichetta: {y[idx]} | attesa FPGA: {attesa_str}")


def main():
    porta = sys.argv[1] if len(sys.argv) > 1 else trova_porta_basys3()
    X_train, X_test, y_train, y_test = carica_dati()

    rete_q = None
    if quantizza_rete is not None:
        rete = addestra_rete(X_train, y_train, N_NASCOSTI, seme=0)
        ris_q = quantizza_rete(rete, X_train, y_train)
        rete_q = ris_q[0] if isinstance(ris_q, tuple) else ris_q

    print(f"connessione a {porta} @ {BAUD_RATE} baud...")
    with serial.Serial(porta, BAUD_RATE, timeout=1) as ser:
        time.sleep(0.5)
        ser.reset_input_buffer()
        ser.reset_output_buffer()

        while True:
            print("\nSeleziona il test da eseguire sulla Basys 3:")
            print("  1 - Cifre 0..9 passo-passo (display + LED)")
            print("  2 - Raffica continua di 50 immagini")
            print("  3 - Casi limite (tutti 0 e tutti 15)")
            print("  4 - Risincronizzazione dopo byte spurii")
            print("  5 - Esegui tutti i test in sequenza")
            print("  0 - Esci")
            scelta = input("scelta: ").strip()

            if scelta == "1":
                test_cifre(ser, X_test, y_test, rete_q)
            elif scelta == "2":
                test_consecutive(ser, X_test, y_test, rete_q)
            elif scelta == "3":
                test_bordo(ser, rete_q)
            elif scelta == "4":
                test_risincronizzazione(ser, X_test, y_test, rete_q)
            elif scelta == "5":
                test_cifre(ser, X_test, y_test, rete_q)
                test_consecutive(ser, X_test, y_test, rete_q)
                test_bordo(ser, rete_q)
                test_risincronizzazione(ser, X_test, y_test, rete_q)
            elif scelta == "0":
                break
            else:
                print("scelta non valida")


if __name__ == "__main__":
    main()