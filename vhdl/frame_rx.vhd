library ieee;
use ieee.std_logic_1164.all;

-- --------------------------------------------------------------------------------------------------
-- File che legge i byte in arrivo da uart_rx.vhd e ricostruisce l'immagine 8x8 (64 pixels da 4 bit)
-- 1. aspetta il SYNC_BYTE = x"80";
-- 2. salva i 64 pixel dell'immagine in ordine (in totale ci sono 65 byte = 64 pixels + 1 SYNC_BYTE);
-- 3. segnalazione della fine della trasmissione, dopo l'ultimo pixel e avvio NN.
-- --------------------------------------------------------------------------------------------------

entity frame_rx is
  port (
    clk : in std_logic;
    rst : in std_logic;
    rx_byte : in std_logic_vector(7 downto 0);  -- buffer contenente un byte di pixel da uart_rx
    rx_valid : in std_logic;  -- a '1' notifica rx_byte che c'� un nuovo byte 
    core_busy : in std_logic;  -- stato operativo della NN
    pixels : out std_logic_vector(255 downto 0);  -- 64 pixels da 4 bit dell'immagine
    start : out std_logic;  -- avvio di rete.vhd
    receiving : out std_logic  -- indica che sta trasmettendo (accensione led 15)
  );
end entity frame_rx;

architecture rtl of frame_rx is
  type frame_state is (wait_sync, read_pixels, wait_ack);
  signal state : frame_state := wait_sync;  -- FSM
  signal pixel_index : natural range 0 to 63 := 0;  -- indice posizionale del pixel
  signal image_buffer : std_logic_vector(255 downto 0) := (others => '0');  -- memorizza l'img in arrivo
  constant SYNC_BYTE : std_logic_vector(7 downto 0) := x"80";  -- byte di sync usato da Python per segnalare inizio nuova img
  
begin
  pixels <= image_buffer;  -- collega in output le uscite dei 64*4 FF
  start <= '1' when state = wait_ack and rst = '0' else '0';  -- avvio NN
  receiving <= '1' when state = read_pixels else '0';  -- alza receiving se in rx

  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        state <= wait_sync;
        pixel_index <= 0;
      else
        case state is
          when wait_sync =>
            if rx_valid = '1' and rx_byte = SYNC_BYTE and core_busy = '0' then  -- inizio rx pixel?
              pixel_index <= 0;  -- rst contatore
              state <= read_pixels;
            end if;

          when read_pixels =>
            if rx_valid = '1' then  -- uart ha mandato qualcosa?
              if rx_byte = SYNC_BYTE then -- inizio nuova img? (0x80 a met� tx => restart)
                pixel_index <= 0;  -- rst contatore
              elsif rx_byte(7 downto 4) = "0000" then  -- pixel valido?
                -- scrivi i 4 bit nel buffer (LSB first)
                image_buffer(4 * pixel_index + 3 downto 4 * pixel_index) <= rx_byte(3 downto 0);
                if pixel_index = 63 then  -- ultimo byte?
                  state <= wait_ack;
                else
                  pixel_index <= pixel_index + 1;
                end if;
              else -- byte non valido (value > 15 && value != x"80") => discard
                state <= wait_sync;
              end if;
            end if;

          when wait_ack =>
            if core_busy = '1' then  -- NN working?
              state <= wait_sync;
            end if;
            
        end case;
      end if;
    end if;
  end process;
end architecture rtl;
