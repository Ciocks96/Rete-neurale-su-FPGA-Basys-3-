-- ReLU + shift + saturazione: comprime output dell'input layer acc1 (18 bit signed) al primo hidden layer h
-- (8 bit unsigned)
--
--   h = min(255, max(0, acc1) >> SHIFT)  ,  con SHIFT = 6
--
-- � tutto combinatorio e non serve il clock: sono sufficienti i bit di acc1.
--   bit 17 = bit di segno      se acc(17) = '1' -> il numero � negativo -> h = 0 (ReLU)
--   bit 16 .. 14       se acc(16 downto 14) = '1' -> acc1 >> 6 supera 255 -> h = 255 (saturazione)
--   bit 13 .. 6        altrimenti sono proprio gli 8 bit di h (shift: bit 5..0)
--
-- Esempi: 6928 -> 108,  -4091 -> 0,  20985 (> 255 * 64) -> 255.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.rete_pkg.all;

entity relu_sat is
  port (
    acc : in  signed(ACC_BIT - 1 downto 0);
    h : out unsigned(H_BIT - 1 downto 0)
  );
end entity relu_sat;

architecture rtl of relu_sat is
  -- Primo bit sopra quelli di h: 6 + 8 = 14
  constant ALTO : integer := SHIFT + H_BIT;
begin

  process (acc)
  begin
    if acc(ACC_BIT - 1) = '1' then  -- bit di segno alto?
      h <= (others => '0');  -- negativo -> ReLU non attiva quel neurone
    elsif acc(ACC_BIT - 2 downto ALTO) /= 0 then  -- bit 16..14 alti?
      h <= (others => '1');  -- overflow -> saturazione a 255
    else
      h <= unsigned(acc(ALTO - 1 downto SHIFT));  -- SHIFT -> estrai bit 13..6 = acc1 >> 6
    end if;
  end process;

end architecture rtl;
