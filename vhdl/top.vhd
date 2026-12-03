-- Top per la Basys 3: riceve un'immagine dal PC sulla seriale e mostra la cifra.
--
--   RsRx ──► uart_rx ──byte──► frame_rx ──start──────► rete ──cifra──► display e LED
--                                 ▲  ◄──occupata──     │
--                       pixels ──► MUX ──pixel─────────┘ (indirizzo)
--
-- Protocollo dal PC: un byte 0x80, poi 64 byte con i pixel (0..15), riga per riga.
-- Baud rate: CLKS_PER_BIT = 100 MHz / baud (10417 per 9600, 868 per 115200),
-- uguale a quello del programma sul PC.
--
-- Uscite:
--   display: la cifra riconosciuta, sulla cifra più a destra (spento fino alla prima immagine)
--   led(3..0): la cifra in binario
--   led(15):   acceso mentre arriva un'immagine
-- btnC: reset.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.rete_pkg.all;

entity top is
  generic (
    CLKS_PER_BIT : positive := 10417            -- 9600 baud
  );
  port (
    clk  : in  std_logic;                       -- 100 MHz, pin W5
    btnC : in  std_logic;                       -- pulsante centrale: reset
    RsRx : in  std_logic;                       -- seriale dal PC (USB-UART)
    led  : out std_logic_vector(15 downto 0);
    seg  : out std_logic_vector(6 downto 0);    -- segmenti g..a, attivi bassi
    dp   : out std_logic;                       -- punto decimale, attivo basso
    an   : out std_logic_vector(3 downto 0)     -- anodi delle 4 cifre, attivi bassi
  );
end entity top;

architecture rtl of top is

  -- Reset: il pulsante non è sincrono con il clock, quindi passa per due flip-flop
  signal rst_meta, rst : std_logic := '1';

  -- uart_rx -> frame_rx
  signal byte    : std_logic_vector(7 downto 0);
  signal byte_ok : std_logic;

  -- frame_rx <-> rete
  signal pixels    : std_logic_vector(N_IN * PIXEL_BIT - 1 downto 0);
  signal start_img : std_logic;
  signal receiving : std_logic;
  signal occupata  : std_logic := '0';
  signal indirizzo : unsigned(5 downto 0);
  signal pixel     : unsigned(PIXEL_BIT - 1 downto 0);

  -- uscite della rete
  signal cifra  : unsigned(3 downto 0);
  signal fine   : std_logic;
  signal mostra : std_logic := '0';             -- '1' dopo la prima immagine

begin

  ---------------------------------------------------------------------------
  -- Reset sincronizzato
  ---------------------------------------------------------------------------
  process (clk)
  begin
    if rising_edge(clk) then
      rst_meta <= btnC;
      rst      <= rst_meta;
    end if;
  end process;

  ---------------------------------------------------------------------------
  -- Ricezione: byte dalla seriale, poi l'immagine intera
  ---------------------------------------------------------------------------
  u_uart : entity work.uart_rx
    generic map (CLKS_PER_BIT => CLKS_PER_BIT)
    port map (clk => clk, rst => rst, rx => RsRx,
              data => byte, data_valid => byte_ok);

  u_frame : entity work.frame_rx
    port map (clk => clk, rst => rst,
              rx_byte => byte, rx_valid => byte_ok, core_busy => occupata,
              pixels => pixels, start => start_img, receiving => receiving);

  -- La rete chiede il pixel k con "indirizzo": lo prendiamo dal buffer da 256 bit
  -- (un MUX 64:1 da 4 bit). Il pixel k occupa i bit 4k+3 .. 4k.
  process (pixels, indirizzo)
  begin
    pixel <= (others => '0');
    for k in 0 to N_IN - 1 loop
      if to_integer(indirizzo) = k then
        pixel <= unsigned(pixels(PIXEL_BIT * k + PIXEL_BIT - 1 downto PIXEL_BIT * k));
      end if;
    end loop;
  end process;

  ---------------------------------------------------------------------------
  -- La rete
  ---------------------------------------------------------------------------
  u_rete : entity work.rete
    port map (clk => clk, rst => rst, start => start_img,
              indirizzo => indirizzo, pixel => pixel,
              h => open, punteggi => open, cifra => cifra, fine => fine);

  -- "occupata" per frame_rx: va a 1 quando la rete parte (start) e torna a 0
  -- quando finisce (fine). Finché è a 1, frame_rx tiene fermi i pixel e non
  -- accetta un'immagine nuova.
  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        occupata <= '0';
        mostra   <= '0';
      else
        if start_img = '1' and occupata = '0' then
          occupata <= '1';
        elsif fine = '1' then
          occupata <= '0';
        end if;
        if fine = '1' then
          mostra <= '1';
        end if;
      end if;
    end if;
  end process;

  ---------------------------------------------------------------------------
  -- Uscite: display a 7 segmenti e LED
  ---------------------------------------------------------------------------
  -- Accesa solo la cifra più a destra: una cifra sola non ha bisogno di
  -- multiplexing. Segmenti attivi bassi, nell'ordine g f e d c b a.
  with to_integer(cifra) select
    seg <= "1000000" when 0,
           "1111001" when 1,
           "0100100" when 2,
           "0110000" when 3,
           "0011001" when 4,
           "0010010" when 5,
           "0000010" when 6,
           "1111000" when 7,
           "0000000" when 8,
           "0010000" when 9,
           "1111111" when others;

  an <= "1110" when mostra = '1' else "1111";
  dp <= '1';

  led(3 downto 0)  <= std_logic_vector(cifra);
  led(14 downto 4) <= (others => '0');
  led(15)          <= receiving;

end architecture rtl;
