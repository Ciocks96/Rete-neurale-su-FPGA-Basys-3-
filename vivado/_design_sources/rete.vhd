-- Rete 64-16-10, versione parallela con 16 MAC (uno per neurone nascosto).
--
--   strato 1: i 16 MAC calcolano i 16 neuroni nascosti, un pixel per ciclo (64 cicli);
--             le ReLU danno i 16 valori h, che vengono salvati nel registro h;
--   strato 2: i MAC 0..9 vengono riusati per le 10 cifre, un h per ciclo (16 cicli);
--   argmax:   la cifra con il punteggio più alto.
--
-- Come si usa:
--   1. start = '1' per un ciclo;
--   2. durante lo strato 1 la rete chiede i pixel uno alla volta: mette su
--      "indirizzo" il numero k del pixel (0..63) e chi sta fuori risponde su
--      "pixel" nello stesso ciclo;
--   3. quando "fine" = '1' (per un ciclo) cifra, punteggi e h sono pronti, e
--      restano fermi fino al prossimo start.
--
-- Stati e cicli:
--   S_RIPOSO --start--> S_CARICA1 --> S_STRATO1 --> S_CARICA2 --> S_STRATO2 --> S_FATTO --> S_RIPOSO
--                       1 ciclo:      64 cicli:      1 ciclo:      16 cicli:      1 ciclo:
--                       acc <- B1     k = 0..63      salva h,      k = 0..15      salva cifra,
--                                                    acc <- B2                    fine = '1' dopo

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.rete_pkg.all;

entity rete is
  port (
    clk       : in  std_logic;
    rst       : in  std_logic;                                     -- reset sincrono, attivo alto
    start     : in  std_logic;                                     -- '1' per un ciclo: nuova immagine
    indirizzo : out unsigned(5 downto 0);                          -- quale pixel serve (k = 0..63)
    pixel     : in  unsigned(PIXEL_BIT - 1 downto 0);              -- il pixel k, nello stesso ciclo
    h         : out std_logic_vector(N_HID * H_BIT - 1 downto 0);       -- h[j] nei bit 8j+7 .. 8j
    punteggi  : out std_logic_vector(N_OUT * ACC_BIT - 1 downto 0);     -- acc2[c] nei bit 18c+17 .. 18c
    cifra     : out unsigned(3 downto 0);                          -- la cifra riconosciuta
    fine      : out std_logic                                      -- '1' per un ciclo: risultati pronti
  );
end entity rete;

architecture rtl of rete is

  -- Controllo
  type stato_t is (S_RIPOSO, S_CARICA1, S_STRATO1, S_CARICA2, S_STRATO2, S_FATTO);
  signal stato   : stato_t := S_RIPOSO;
  signal k       : unsigned(5 downto 0) := (others => '0');   -- pixel (0..63) o h (0..15)
  signal strato2 : std_logic;                                 -- '1' quando si lavora sullo strato 2

  -- Comandi dei MAC: 0..9 lavorano in tutti e due gli strati, 10..15 solo nel primo
  signal carica1, somma1 : std_logic;
  signal carica12, somma12 : std_logic;

  -- Ingresso comune a tutti i MAC: il pixel k (strato 1) oppure h[k] (strato 2)
  signal ingresso : unsigned(H_BIT - 1 downto 0);

  -- Righe delle ROM: riga k di W1 (16 pesi) e riga k di W2 (10 pesi)
  signal riga_w1 : std_logic_vector(N_HID * PESO_BIT - 1 downto 0);
  signal riga_w2 : std_logic_vector(N_OUT * PESO_BIT - 1 downto 0);

  type peso_t is array (0 to N_HID - 1) of signed(PESO_BIT - 1 downto 0);
  type acc_t  is array (0 to N_HID - 1) of signed(ACC_BIT - 1 downto 0);
  type h_t    is array (0 to N_HID - 1) of unsigned(H_BIT - 1 downto 0);
  signal carica_j, somma_j : std_logic_vector(N_HID - 1 downto 0);
  signal peso    : peso_t;
  signal bias    : acc_t;
  signal acc     : acc_t;
  signal h_int   : h_t;                                     -- uscite delle ReLU
  signal h_reg   : h_t := (others => (others => '0'));      -- h salvati per lo strato 2

  -- Argmax
  signal punteggi_int : std_logic_vector(N_OUT * ACC_BIT - 1 downto 0);
  signal cifra_int    : unsigned(3 downto 0);
  signal cifra_reg    : unsigned(3 downto 0) := (others => '0');
  signal fine_reg     : std_logic := '0';

begin

  ---------------------------------------------------------------------------
  -- Controllo: macchina a stati + contatore k
  ---------------------------------------------------------------------------
  process (clk)
  begin
    if rising_edge(clk) then
      fine_reg <= '0';
      if rst = '1' then
        stato <= S_RIPOSO;
        k     <= (others => '0');
      else
        case stato is
          when S_RIPOSO =>
            if start = '1' then
              stato <= S_CARICA1;
            end if;

          when S_CARICA1 =>                  -- i 16 MAC prendono B1
            k     <= (others => '0');
            stato <= S_STRATO1;

          when S_STRATO1 =>                  -- un pixel per ciclo
            if k = N_IN - 1 then
              stato <= S_CARICA2;
            else
              k <= k + 1;
            end if;

          when S_CARICA2 =>                  -- salva gli h, i MAC 0..9 prendono B2
            h_reg <= h_int;
            k     <= (others => '0');
            stato <= S_STRATO2;

          when S_STRATO2 =>                  -- un h per ciclo
            if k = N_HID - 1 then
              stato <= S_FATTO;
            else
              k <= k + 1;
            end if;

          when S_FATTO =>                    -- salva la cifra
            cifra_reg <= cifra_int;
            fine_reg  <= '1';
            stato     <= S_RIPOSO;
        end case;
      end if;
    end if;
  end process;

  strato2  <= '1' when stato = S_CARICA2 or stato = S_STRATO2 else '0';
  carica1  <= '1' when stato = S_CARICA1 else '0';
  somma1   <= '1' when stato = S_STRATO1 else '0';
  carica12 <= '1' when stato = S_CARICA1 or stato = S_CARICA2 else '0';
  somma12  <= '1' when stato = S_STRATO1 or stato = S_STRATO2 else '0';

  ---------------------------------------------------------------------------
  -- Dati: lo stesso ingresso va a tutti i MAC, ognuno con il suo peso
  ---------------------------------------------------------------------------
  indirizzo <= k;
  ingresso  <= h_reg(to_integer(k(3 downto 0))) when strato2 = '1' else
               resize(pixel, H_BIT);                    -- 4 bit -> 8 bit (zeri davanti)
  riga_w1   <= W1(to_integer(k));                       -- ROM W1: riga k (k = 0..63)
  riga_w2   <= W2(to_integer(k(3 downto 0)));           -- ROM W2: riga k (k = 0..15)

  neuroni : for j in 0 to N_HID - 1 generate

    -- MAC 0..9: due strati, quindi un MUX su peso e bias
    due_strati : if j < N_OUT generate
      carica_j(j) <= carica12;
      somma_j(j)  <= somma12;
      peso(j) <= signed(riga_w2(PESO_BIT * j + PESO_BIT - 1 downto PESO_BIT * j)) when strato2 = '1' else
                 signed(riga_w1(PESO_BIT * j + PESO_BIT - 1 downto PESO_BIT * j));
      bias(j) <= to_signed(B2(j), ACC_BIT) when strato2 = '1' else
                 to_signed(B1(j), ACC_BIT);
    end generate due_strati;

    -- MAC 10..15: solo strato 1
    solo_strato1 : if j >= N_OUT generate
      carica_j(j) <= carica1;
      somma_j(j)  <= somma1;
      peso(j) <= signed(riga_w1(PESO_BIT * j + PESO_BIT - 1 downto PESO_BIT * j));
      bias(j) <= to_signed(B1(j), ACC_BIT);
    end generate solo_strato1;

    mac_j : entity work.mac
      port map (clk      => clk,
                carica   => carica_j(j),
                somma    => somma_j(j),
                ingresso => ingresso,
                peso     => peso(j),
                bias     => bias(j),
                acc      => acc(j));

    relu_j : entity work.relu_sat
      port map (acc => acc(j),
                h   => h_int(j));

    h(H_BIT * j + H_BIT - 1 downto H_BIT * j) <= std_logic_vector(h_reg(j));

  end generate neuroni;

  ---------------------------------------------------------------------------
  -- Argmax sui punteggi dei MAC 0..9
  ---------------------------------------------------------------------------
  punteggi_bit : for c in 0 to N_OUT - 1 generate
    punteggi_int(ACC_BIT * c + ACC_BIT - 1 downto ACC_BIT * c) <= std_logic_vector(acc(c));
  end generate punteggi_bit;

  scelta : entity work.argmax
    port map (punteggi => punteggi_int,
              cifra    => cifra_int);

  punteggi <= punteggi_int;
  cifra    <= cifra_reg;
  fine     <= fine_reg;

end architecture rtl;
