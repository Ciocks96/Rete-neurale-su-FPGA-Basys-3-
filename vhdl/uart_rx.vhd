library ieee;
use ieee.std_logic_1164.all;

-- -----------------------------------------------------------------------------------------------------
-- File che legge il segnale dalla USB (pin B18) ed esegue i seguenti tasks (ricevitore):
-- 1. rileva lo start bit;
-- 2. campiona gli 8 bit di dati;
-- 3. segnala al resto del circuito che è arrivato un byte generando un impulso di 1 ciclo (data_valid).
-- -----------------------------------------------------------------------------------------------------

entity uart_rx is
  generic (
    CLKS_PER_BIT : positive := 5208  -- # di colpi di clk per singolo bit UART
  );
  port (
    clk : in  std_logic;
    rst : in  std_logic;  -- reset sincrono, attivo alto
    rx : in  std_logic;  -- asincrono, '1' a riposo  
    data : out std_logic_vector(7 downto 0);  -- output stabile
    data_valid : out std_logic  -- notifica frame_rx che data può essere letto
  );
end entity uart_rx;

architecture rtl of uart_rx is
  type rx_state is (idle, start_bit, data_bits, stop_bit, wait_idle);  -- FSM
  signal state : rx_state := idle;  -- inizializzazione stato = idle
  signal rx_meta, rx_sync : std_logic := '1';  -- segnali di sincronizzazione
  signal elapsed : natural range 0 to CLKS_PER_BIT - 1 := 0;  -- cronometro del bit
  signal bit_index : natural range 0 to 7 := 0;  -- posizione del bit campionato
  signal received : std_logic_vector(7 downto 0) := (others => '0');  -- buffer dei bit provenienti da UART (raw)

-- metadati per Vivado 
  attribute ASYNC_REG : string;
  attribute ASYNC_REG of rx_meta, rx_sync : signal is "TRUE";  -- assegnazione dell'attributo
-- rx_meta e rx_sync sono FF che formano un sincronizzatore per segnali asincroni esterni, come rx

begin
-- controllo che verifica la veridicità della condizione (per Simulation e Synthesis)
-- condizione da controllare: (CLKS_PER_BIT / 2) - 1
  assert CLKS_PER_BIT >= 4 report "CLKS_PER_BIT must be at least 4"
    severity failure;

-- sincronizzatore a 2 stadi
  process (clk)
  begin
    if rising_edge(clk) then
      rx_meta <= rx;
      rx_sync <= rx_meta;
    end if;
  end process;

-- FSM del ricevitore UART
  process (clk)
  begin
    if rising_edge(clk) then
      data_valid <= '0';
      if rst = '1' then
        state <= wait_idle;
        elapsed <= 0;
        bit_index <= 0;
        received <= (others => '0');
        data <= (others => '0');
      else
        case state is
          when idle =>
            if rx_sync = '0' then
              elapsed <= 0;  -- rst timer
              state <= start_bit;
            end if;

          when start_bit =>
            if elapsed = CLKS_PER_BIT / 2 - 1 then  -- metà bit?
              elapsed <= 0;  -- rst timer
              if rx_sync = '0' then  -- inizia la rx
                bit_index <= 0;
                state <= data_bits;
              else 
                state <= idle; -- possibile disturbo, non era uno start bit
              end if;
            else
              elapsed <= elapsed + 1;
            end if;

          when data_bits =>
            if elapsed = CLKS_PER_BIT - 1 then  -- timer ha aspettato bit intero?
              elapsed <= 0;
              received(bit_index) <= rx_sync;  -- invia bit a received in posizione bit_index (LSB first)
              if bit_index = 7 then  -- received pieno?
                state <= stop_bit;
              else
                bit_index <= bit_index + 1;  -- avanza nella rx
              end if;
            else
              elapsed <= elapsed + 1;
            end if;

          when stop_bit =>
            if elapsed = CLKS_PER_BIT - 1 then
              elapsed <= 0;
              if rx_sync = '1' then
                data <= received;  -- copia il byte su data
                data_valid <= '1';
                state <= idle;
              else
                state <= wait_idle; -- errore
              end if;
            else
              elapsed <= elapsed + 1;
            end if;

          when wait_idle =>
            if rx_sync = '1' then
              state <= idle;  -- torna in idle se stabilizzato
            end if;
        end case;
      end if;
    end if;
  end process;
end architecture rtl;
