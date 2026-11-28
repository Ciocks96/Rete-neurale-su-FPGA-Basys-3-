-- Testbench di relu_sat: prova i casi importanti, compresi i bordi.
-- Il blocco non ha clock: si mette un valore, si aspetta 1 ns e si controlla.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.rete_pkg.all;

entity tb_relu_sat is
end entity tb_relu_sat;

architecture sim of tb_relu_sat is

  type caso_t is record
    acc    : integer;    -- ingresso
    atteso : integer;    -- h atteso
  end record;
  type casi_t is array (natural range <>) of caso_t;

  constant CASI : casi_t := (
    (6928, 108),         -- neurone 0, prima immagine di test
    (0, 0),              -- zero
    (-1, 0),             -- negativo piccolo: ReLU
    (-4091, 0),          -- il più negativo osservato sui dati
    (-131072, 0),        -- il più negativo con 18 bit
    (63, 0),             -- sotto 64: lo shift dà 0
    (64, 1),             -- 64 >> 6 = 1
    (16319, 254),        -- appena sotto il bordo
    (16320, 255),        -- 16320 >> 6 = 255: ancora senza saturazione
    (16383, 255),        -- 255,98: ancora 255
    (16384, 255),        -- 16384 >> 6 = 256: satura
    (20985, 255),        -- il caso peggiore di acc1
    (131071, 255)        -- il più grande con 18 bit
  );

  signal acc : signed(ACC_BIT - 1 downto 0) := (others => '0');
  signal h   : unsigned(H_BIT - 1 downto 0);

begin

  uut : entity work.relu_sat
    port map (acc => acc, h => h);

  process
    variable errori : integer := 0;
  begin
    for i in CASI'range loop
      acc <= to_signed(CASI(i).acc, ACC_BIT);
      wait for 1 ns;
      if to_integer(h) /= CASI(i).atteso then
        report "acc1 = " & integer'image(CASI(i).acc) &
               ": atteso " & integer'image(CASI(i).atteso) &
               ", ottenuto " & integer'image(to_integer(h))
          severity error;
        errori := errori + 1;
      end if;
    end loop;

    report "fine simulazione: " & integer'image(CASI'length) & " casi, " &
           integer'image(errori) & " errori";
    wait;
  end process;

end architecture sim;
