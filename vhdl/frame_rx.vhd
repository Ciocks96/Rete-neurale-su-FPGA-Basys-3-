library ieee;
use ieee.std_logic_1164.all;

-- ------------------------------------------------------------------------
-- File che legge i byte in arrivo da uart_rx.vhd e ricostruisce l'imamgine
-- 1. aspetta il primo byte ricevuto ;
-- 2. salva i 64 pixel dell'immagine in ordine;
-- 3. segnalazione della fine della trasmissione, dopo l'ultimo pixel.
-- ------------------------------------------------------------------------

entity frame_rx is
  port (
    clk       : in  std_logic;
    rst       : in  std_logic;
    rx_byte   : in  std_logic_vector(7 downto 0);
    rx_valid  : in  std_logic;
    core_busy : in  std_logic;
    pixels    : out std_logic_vector(255 downto 0);
    start     : out std_logic;
    receiving : out std_logic
  );
end entity frame_rx;

architecture rtl of frame_rx is
  type frame_state is (wait_sync, read_pixels, wait_ack, wait_done);
  signal state : frame_state := wait_sync;
  signal pixel_index : natural range 0 to 63 := 0;
  signal image_buffer : std_logic_vector(255 downto 0) := (others => '0');
  constant SYNC_BYTE : std_logic_vector(7 downto 0) := x"80";
begin
  pixels    <= image_buffer;
  start     <= '1' when state = wait_ack and rst = '0' else '0';
  receiving <= '1' when state = read_pixels else '0';

  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        state       <= wait_sync;
        pixel_index <= 0;
      else
        case state is
          when wait_sync =>
            if rx_valid = '1' and rx_byte = SYNC_BYTE and core_busy = '0' then
              pixel_index <= 0;
              state       <= read_pixels;
            end if;

          when read_pixels =>
            if rx_valid = '1' then
              if rx_byte = SYNC_BYTE then
                -- A new marker starts a new image.
                pixel_index <= 0;
              elsif rx_byte(7 downto 4) = "0000" then
                image_buffer(4 * pixel_index + 3 downto 4 * pixel_index)
                  <= rx_byte(3 downto 0);
                if pixel_index = 63 then
                  state <= wait_ack;
                else
                  pixel_index <= pixel_index + 1;
                end if;
              else
                state <= wait_sync;
              end if;
            end if;

          when wait_ack =>
            if core_busy = '1' then
              state <= wait_done;
            end if;

          when wait_done =>
            if core_busy = '0' then
              if rx_valid = '1' and rx_byte = SYNC_BYTE then
                pixel_index <= 0;
                state       <= read_pixels;
              else
                state <= wait_sync;
              end if;
            end if;
        end case;
      end if;
    end if;
  end process;
end architecture rtl;
