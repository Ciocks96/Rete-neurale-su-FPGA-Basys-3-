library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.rete_pkg.all;  -- generato da Python in esporta.py

entity top is
  generic (
    CLKS_PER_BIT : positive := 5208  -- 9600 baud a 50 MHz
  );
  port (
    clk : in  std_logic;  -- 50 MHz, pin W5
    btnC : in  std_logic;  -- pulsante centrale: reset
    RsRx : in  std_logic;  -- seriale dal PC (USB-UART)
    led : out std_logic_vector(15 downto 0);
    seg : out std_logic_vector(6 downto 0);  -- segmenti 0..6, attivi bassi
    dp : out std_logic;  -- punto decimale, attivo basso
    an : out std_logic_vector(3 downto 0)  -- anodi delle 4 cifre, attivi bassi
  );
end entity top;

architecture rtl of top is

  ------------------------------------------
  -- 1. Dichiarazione del Clocking Wizard
  ------------------------------------------
  component clk_wiz_50Mhz
    port (
      clk_out1 : out std_logic;
      reset : in std_logic;
      clk_in1 : in  std_logic
    );
  end component;

  -- Nuovo segnale di clock a 50 MHz
  signal clk_50 : std_logic;

  -- Reset: pulsante scatena evento asincrono rispetto al clock, quindi passa per due FF
  signal rst_meta, rst : std_logic := '1';

  signal byte : std_logic_vector(7 downto 0);  -- byte in arrivo gestito da uart_rx e usato da frame_rx
  signal byte_ok : std_logic;

  -- frame_rx <-> rete
  signal pixels : std_logic_vector(N_IN * PIXEL_BIT - 1 downto 0);
  signal start_img : std_logic;
  signal receiving : std_logic;
  signal occupata : std_logic := '0';
  signal indirizzo : unsigned(5 downto 0);
  signal pixel : unsigned(PIXEL_BIT - 1 downto 0);

  -- uscite della rete
  signal cifra : unsigned(3 downto 0);
  signal fine : std_logic;
  signal mostra : std_logic := '0';  -- '0' all'avvio, '1' dopo la prima immagine
  signal seg_cifra : std_logic_vector(6 downto 0);

begin

  --------------------------------------------------------------
  -- 2. Istanziazione del Clocking Wizard: 100 MHz -> 50 MHz
  --------------------------------------------------------------
  u_clk_wiz : clk_wiz_50Mhz
    port map (
      clk_in1 => clk,
      reset => '0',
      clk_out1 => clk_50
    );

  ----------------------------------------------
  -- 3. Reset sincronizzato su clk_50
  ----------------------------------------------
  process (clk_50)
  begin
    if rising_edge(clk_50) then
      rst_meta <= btnC;
      rst <= rst_meta;
    end if;
  end process;

  ---------------------------------------------------------------------------
  -- 4. Ricezione dei byte dalla seriale per ricostruire l'immagine intera
  ---------------------------------------------------------------------------
  -- istanziazione e integrazione dei moduli uart_rx e frame_rx
  u_uart : entity work.uart_rx
    generic map (CLKS_PER_BIT => CLKS_PER_BIT)
    port map (clk => clk_50, rst => rst, rx => RsRx,
              data => byte, data_valid => byte_ok);

  u_frame : entity work.frame_rx
    port map (clk => clk_50, rst => rst,
              rx_byte => byte, rx_valid => byte_ok, core_busy => occupata,
              pixels => pixels, start => start_img, receiving => receiving);

  -- MUX combinatorio dei pixel (frame_rx -> rete)
  process (pixels, indirizzo)
  begin
    pixel <= (others => '0');
    for k in 0 to N_IN - 1 loop  -- creazione rete di MUX in parallelo
      if to_integer(indirizzo) = k then  -- segnale di selezione
        pixel <= unsigned(pixels(PIXEL_BIT * k + PIXEL_BIT - 1 downto PIXEL_BIT * k));
      end if;
    end loop;
  end process;

  --------------------------
  -- 5. Gestione della NN
  --------------------------
  u_rete : entity work.rete
    port map (clk => clk_50, rst => rst, start => start_img,
              indirizzo => indirizzo, pixel => pixel,
              h => open, punteggi => open, cifra => cifra, fine => fine);

  process (clk_50)
  begin
    if rising_edge(clk_50) then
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

  ----------------------------------------
  -- Uscite: display a 7 segmenti e LED
  ----------------------------------------  
  with to_integer(cifra) select
  seg_cifra <= "1000000" when 0,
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

  seg <= seg_cifra when mostra = '1' else "0111111";
  an <= "1110";
  dp <= '1';  -- dot del display 7 segmenti spento
  

  led(3 downto 0) <= std_logic_vector(cifra);
  led(14 downto 4) <= (others => '0');
  led(15) <= receiving;

end architecture rtl;