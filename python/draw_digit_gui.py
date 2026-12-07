"""App per disegnare una cifra, vedere cosa arriva alla rete e mandarla alla Basys 3.

- a sinistra si disegna con il mouse (tasto destro o pulsante: cancella);
- a destra l'anteprima 8x8 (valori 0..15) che viene mandata alla scheda;
- sotto la cifra calcolata in Python con la stessa rete intera della scheda:
  il display della Basys 3 deve mostrare la stessa cifra.

La pre-elaborazione rifà quello che è stato fatto per creare il dataset di
sklearn: cifra centrata che riempie una griglia 32x32 in bianco e nero, poi in
ogni blocco 4x4 si contano i pixel con inchiostro (0..16) e si normalizza il
picco a 15 per mantenere pieno contrasto anche sulle cifre con tratto lungo (es. 8).

Uso (dalla cartella python/):
    python disegna.py                 cerca da solo la porta della Basys 3
    python disegna.py COM4            porta indicata a mano
    python disegna.py --senza-scheda  solo disegno, anteprima e previsione
"""
import re
import sys
import time
import tkinter as tk
from pathlib import Path

import numpy as np

PIXEL_MAX = 15            # pixel a 4 bit

# =============================================================================
# Seriale e rete di riferimento
# =============================================================================

BAUD_RATE = 9600          # uguale a CLKS_PER_BIT nel top (50 MHz / 9600 = 5208)
BYTE_SINCRONISMO = 0x80   # inizio immagine (i pixel valgono al massimo 15)
PAUSA_FRAME_S = 0.08      # 65 byte a 9600 baud richiedono circa 68 ms


def trova_porta_basys3():
    """Cerca la seriale della Basys 3 (chip FTDI, vendor id 0x0403). La scheda ne
    crea due, JTAG e seriale: la seriale è di solito quella con il numero più alto."""
    from serial.tools import list_ports
    porte = list(list_ports.comports())
    ftdi = sorted(p.device for p in porte if p.vid == 0x0403)
    if ftdi:
        return ftdi[-1]
    elenco = ", ".join(p.device for p in porte) or "nessuna"
    sys.exit(f"Non trovo la Basys 3 (porte trovate: {elenco}). "
             "Passa la porta a mano, es. python disegna.py COM4")


def invia_immagine(ser, griglia_8x8):
    """Manda 0x80 e i 64 pixel, riga per riga."""
    ser.write(bytes([BYTE_SINCRONISMO] + [int(p) for p in griglia_8x8.ravel()]))
    ser.flush()


FILE_RETE = Path(__file__).resolve().parent.parent / "vhdl" / "rete_pkg.vhd"


def leggi_rete_pkg(percorso=FILE_RETE):
    """Legge pesi, bias e shift da rete_pkg.vhd: è la rete che sta sulla scheda,
    quindi non serve riaddestrare niente all'avvio."""
    testo = Path(percorso).read_text(encoding="latin-1")    # gli accenti non contano

    def righe_hex(nome, n_colonne):
        blocco = re.search(rf"constant {nome} : {nome}_t := \((.*?)\);", testo, re.S).group(1)
        righe = []
        for esadecimale in re.findall(r'x"([0-9A-Fa-f]+)"', blocco):
            valore = int(esadecimale, 16)
            # la colonna j occupa i bit 8j+7 .. 8j (colonna 0 a destra)
            byte = [(valore >> (8 * j)) & 0xFF for j in range(n_colonne)]
            righe.append([b - 256 if b > 127 else b for b in byte])   # complemento a 2
        return np.array(righe, dtype=np.int64)

    def interi(nome):
        blocco = re.search(rf"constant {nome} : {nome}_t := \((.*?)\);", testo, re.S).group(1)
        return np.array([int(v) for v in blocco.split(",")], dtype=np.int64)

    shift = int(re.search(r"constant SHIFT\s*: integer := (\d+);", testo).group(1))
    return {"W1": righe_hex("W1", 16), "W2": righe_hex("W2", 10),
            "B1": interi("B1"), "B2": interi("B2"), "SHIFT": shift}


def calcola_attesa_fpga(rete, griglia_8x8):
    """La cifra calcolata come sulla scheda: stessi interi, stessa ReLU con
    shift e saturazione a 255, a parità vince l'indice più basso."""
    x = griglia_8x8.reshape(64).astype(np.int64)
    acc1 = x @ rete["W1"] + rete["B1"]
    h = np.minimum(255, np.maximum(acc1, 0) >> rete["SHIFT"])
    acc2 = h @ rete["W2"] + rete["B2"]
    return int(acc2.argmax())


# =============================================================================
# Pre-elaborazione: dai tratti disegnati ai 64 pixel 0..15
# =============================================================================

GRIGLIA = 32          # il dataset nasce da immagini 32x32 in bianco e nero
BLOCCO = 4            # 32 / 4 = 8 blocchi per lato -> immagine 8x8
INCHIOSTRO = 313      # pixel accesi in media su 1024 nelle cifre del dataset
PASSO_MIN = 4         # punti del mouse più vicini di 4 pixel vengono saltati


def normalizza(tratti, raggio):
    """Centra il disegno nella griglia 32x32 riempiendo l'altezza e limitando
    l'eccessiva larghezza (in load_digits le cifre sono slanciate)."""
    punti = np.vstack(tratti)
    minimo, massimo = punti.min(axis=0), punti.max(axis=0)
    estensione = np.maximum(massimo - minimo, 1e-9)
    # Se la cifra è larga quasi quanto è alta (es. un 8 panciuto), la stringe
    # leggermente in orizzontale per mantenere la "vita" centrale visibile in 8x8
    rapporto = estensione[0] / estensione[1]
    fattore_x = min(1.0, 0.72 / rapporto) if rapporto > 0.72 else 1.0

    lato = estensione.max()
    scala = (GRIGLIA - 2 * raggio) / lato
    centro = (minimo + massimo) / 2
    out = []
    for t in tratti:
        centrato = (t - centro) * scala
        centrato[:, 0] *= fattore_x
        out.append(centrato + GRIGLIA / 2)
    return out


def distanze(tratti):
    """Per ognuno dei 32x32 pixel, la distanza dal suo centro al tratto più vicino."""
    y, x = np.mgrid[0:GRIGLIA, 0:GRIGLIA] + 0.5
    centri = np.stack([x.ravel(), y.ravel()], axis=1)                  # 1024 x 2
    # tutti i segmenti di tutti i tratti (un clic isolato è un segmento lungo zero)
    a = np.vstack([t[:-1] if len(t) > 1 else t for t in tratti])
    b = np.vstack([t[1:] if len(t) > 1 else t for t in tratti])
    ab = b - a
    lung2 = np.maximum((ab ** 2).sum(axis=1), 1e-12)
    # per ogni pixel e ogni segmento: il punto del segmento più vicino al pixel
    s = np.clip(((centri[:, None, :] - a) * ab).sum(axis=2) / lung2, 0, 1)
    vicino = a + s[..., None] * ab
    d = np.sqrt(((centri[:, None, :] - vicino) ** 2).sum(axis=2)).min(axis=1)
    return d.reshape(GRIGLIA, GRIGLIA)


def griglia_32(tratti):
    """Il disegno in bianco e nero su 32x32. Lo spessore della penna viene scelto
    in modo che ci sia circa la stessa quantità di inchiostro delle cifre del
    dataset (313 pixel accesi): così non conta quanto grande o grosso si disegna."""
    basso, alto = 0.5, 6.0
    for _ in range(8):                                                # bisezione
        raggio = (basso + alto) / 2
        accesi = (distanze(normalizza(tratti, raggio)) <= raggio).sum()
        if accesi < INCHIOSTRO:
            basso = raggio
        else:
            alto = raggio
    return distanze(normalizza(tratti, raggio)) <= raggio


def preprocessa_8x8(tratti):
    """Conta i pixel accesi in ogni blocco 4x4 e normalizza il picco a 15."""
    tratti = [np.array(t, dtype=float) for t in tratti if len(t)]
    if not tratti:
        return np.zeros((8, 8), dtype=np.uint8)
    conteggi = griglia_32(tratti).reshape(8, BLOCCO, 8, BLOCCO).sum(axis=(1, 3)).astype(float)
    massimo = conteggi.max()
    if massimo > 0:
        # Ripristina il contrasto pieno 0..15 anche quando il tratto è lungo (come nell'8)
        conteggi = np.rint(conteggi * (PIXEL_MAX / massimo))
    return np.clip(conteggi, 0, PIXEL_MAX).astype(np.uint8)


# =============================================================================
# Interfaccia
# =============================================================================

DIM_CANVAS = 280       # area di disegno 280x280
RAGGIO_PENNELLO = 7   # spessore del tratto a schermo (solo estetico: lo
                       # spessore vero lo sceglie griglia_32)
DIM_ANTEPRIMA = 200    # riquadro 200x200 per i 64 pixel inviati


class AppDisegnoFPGA:
    def __init__(self, root, ser, rete_q):
        self.root = root
        self.ser = ser                 # None = senza scheda
        self.rete_q = rete_q

        self.root.title("Riconoscimento Cifre in Tempo Reale - Basys 3 FPGA")
        self.root.resizable(False, False)

        # I tratti disegnati: lista di tratti, ognuno una lista di punti (x, y)
        self.tratti = []
        self.ultimo_invio = 0.0
        self.ultimo_pacchetto = None

        self._costruisci_interfaccia()
        self._aggiorna_anteprima(np.zeros((8, 8), dtype=np.uint8))

    def _costruisci_interfaccia(self):
        frame_principale = tk.Frame(self.root, padx=16, pady=16)
        frame_principale.pack()

        # --- Colonna sinistra: area di disegno ---
        col_sx = tk.Frame(frame_principale)
        col_sx.grid(row=0, column=0, padx=(0, 20))

        tk.Label(col_sx, text="Disegna una cifra (0-9)", font=("Arial", 12, "bold")).pack(pady=(0, 6))
        self.canvas = tk.Canvas(
            col_sx,
            width=DIM_CANVAS,
            height=DIM_CANVAS,
            bg="black",
            cursor="crosshair",
            highlightthickness=2,
            highlightbackground="#555555",
        )
        self.canvas.pack()

        # Eventi del mouse
        self.canvas.bind("<ButtonPress-1>", self._inizio_tratto)
        self.canvas.bind("<B1-Motion>", self._disegna_tratto)
        self.canvas.bind("<ButtonRelease-1>", self._fine_tratto)
        self.canvas.bind("<ButtonPress-3>", lambda e: self.pulisci())   # Windows/Linux
        self.canvas.bind("<ButtonPress-2>", lambda e: self.pulisci())   # tasto destro su Mac

        tk.Button(
            col_sx,
            text="Cancella (Tasto Destro)",
            font=("Arial", 11),
            command=self.pulisci,
            pady=6,
        ).pack(fill="x", pady=(10, 0))

        # --- Colonna destra: anteprima 8x8 inviata all'FPGA e risultato ---
        col_dx = tk.Frame(frame_principale)
        col_dx.grid(row=0, column=1, sticky="n")

        tk.Label(col_dx, text="Input FPGA (8x8, 0..15)", font=("Arial", 12, "bold")).pack(pady=(0, 6))
        self.canvas_8x8 = tk.Canvas(
            col_dx,
            width=DIM_ANTEPRIMA,
            height=DIM_ANTEPRIMA,
            bg="black",
            highlightthickness=2,
            highlightbackground="#555555",
        )
        self.canvas_8x8.pack()

        self.lbl_predizione = tk.Label(
            col_dx,
            text="Attesa FPGA: -",
            font=("Arial", 18, "bold"),
            fg="#0066CC",
            pady=12,
        )
        self.lbl_predizione.pack()

        stato = (f"Connesso a {self.ser.port} @ {BAUD_RATE} baud" if self.ser
                 else "Senza scheda: solo anteprima e previsione")
        tk.Label(col_dx, text=stato, font=("Arial", 9), fg="#444444").pack()

    def _traccia_segmento(self, x0, y0, x1, y1):
        """Disegna il tratto a schermo (i punti veri sono in self.tratti)."""
        self.canvas.create_line(
            x0, y0, x1, y1,
            fill="white",
            width=RAGGIO_PENNELLO * 2,
            capstyle=tk.ROUND,
            smooth=True,
        )

    def _inizio_tratto(self, evento):
        self.tratti.append([(evento.x, evento.y)])
        self._traccia_segmento(evento.x, evento.y, evento.x, evento.y)
        self._elabora_e_invia(forza_invio=False)

    def _disegna_tratto(self, evento):
        if not self.tratti:
            return
        x0, y0 = self.tratti[-1][-1]
        # i punti troppo vicini al precedente non aggiungono niente e rallentano
        if max(abs(evento.x - x0), abs(evento.y - y0)) < PASSO_MIN:
            return
        self.tratti[-1].append((evento.x, evento.y))
        self._traccia_segmento(x0, y0, evento.x, evento.y)
        self._elabora_e_invia(forza_invio=False)

    def _fine_tratto(self, evento):
        # Al rilascio del mouse garantiamo l'invio dell'immagine finale completa
        self._elabora_e_invia(forza_invio=True)

    def _aggiorna_anteprima(self, griglia_8x8):
        self.canvas_8x8.delete("all")
        cella = DIM_ANTEPRIMA / 8.0
        for r in range(8):
            for c in range(8):
                val = int(griglia_8x8[r, c])
                intensita = int((val / PIXEL_MAX) * 255)
                colore = f"#{intensita:02x}{intensita:02x}{intensita:02x}"
                self.canvas_8x8.create_rectangle(
                    c * cella, r * cella, (c + 1) * cella, (r + 1) * cella,
                    fill=colore, outline="#222222",
                )

    def _elabora_e_invia(self, forza_invio=False):
        ora = time.perf_counter()
        trascorso = ora - self.ultimo_invio

        # Durante il disegno rispettiamo la pausa minima di 80 ms per 9600 baud
        if not forza_invio and trascorso < PAUSA_FRAME_S:
            return

        griglia_8x8 = preprocessa_8x8(self.tratti)
        self._aggiorna_anteprima(griglia_8x8)

        # Evita invii duplicati se la griglia 8x8 non è cambiata
        byte_grezzi = griglia_8x8.tobytes()
        if not forza_invio and byte_grezzi == self.ultimo_pacchetto:
            return

        if self.ser is not None:
            # Se l'ultimo frame è partito da meno di 80 ms, aspettiamo il residuo
            # per non accavallare i byte sulla UART
            if forza_invio and trascorso < PAUSA_FRAME_S:
                time.sleep(PAUSA_FRAME_S - trascorso)
            invia_immagine(self.ser, griglia_8x8)
        self.ultimo_invio = time.perf_counter()
        self.ultimo_pacchetto = byte_grezzi

        # Calcolo locale con il modello di riferimento, da confrontare col display
        attesa = calcola_attesa_fpga(self.rete_q, griglia_8x8)
        if attesa is not None:
            self.lbl_predizione.config(text=f"Attesa FPGA: {attesa}  (0b{attesa:04b})")

    def pulisci(self):
        self.canvas.delete("all")
        self.tratti = []
        self.ultimo_pacchetto = None
        self._aggiorna_anteprima(np.zeros((8, 8), dtype=np.uint8))
        self.lbl_predizione.config(text="Attesa FPGA: -")


def main():
    argomenti = [a for a in sys.argv[1:] if not a.startswith("--")]
    senza_scheda = "--senza-scheda" in sys.argv

    rete_q = leggi_rete_pkg()                  # pesi presi da vhdl/rete_pkg.vhd

    if senza_scheda:
        root = tk.Tk()
        AppDisegnoFPGA(root, None, rete_q)
        root.mainloop()
        return

    import serial
    porta = argomenti[0] if argomenti else trova_porta_basys3()
    print(f"Apertura seriale {porta} @ {BAUD_RATE} baud...")
    with serial.Serial(porta, BAUD_RATE, timeout=1) as ser:
        time.sleep(0.5)
        ser.reset_input_buffer()
        ser.reset_output_buffer()

        root = tk.Tk()
        AppDisegnoFPGA(root, ser, rete_q)
        root.mainloop()


if __name__ == "__main__":
    main()