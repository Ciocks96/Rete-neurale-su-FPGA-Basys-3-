-- ReLU + shift + saturazione: da acc1 (18 bit con segno) a h (8 bit senza segno).
--
--   h = min(255, max(0, acc1) >> SHIFT)       con SHIFT = 6
--
-- È tutto combinatorio (niente clock): basta guardare i bit di acc1.
--   bit 17           segno: se è 1 il numero è negativo        -> h = 0   (ReLU)
--   bit 16 .. 14     se uno è 1, acc1 >> 6 supera 255          -> h = 255 (saturazione)
--   bit 13 .. 6      altrimenti sono proprio gli 8 bit di h     (shift: i bit 5..0 si buttano)
--
-- Esempi: 6928 -> 108,  -4091 -> 0,  20985 (> 255 * 64) -> 255.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.rete_pkg.all;

entity relu_sat is
  port (
    acc : in  signed(ACC_BIT - 1 downto 0);
    h   : out unsigned(H_BIT - 1 downto 0)
  );
end entity relu_sat;

architecture rtl of relu_sat is
  -- Primo bit sopra quelli di h: 6 + 8 = 14
  constant ALTO : integer := SHIFT + H_BIT;
begin

  process (acc)
  begin
    if acc(ACC_BIT - 1) = '1' then
      h <= (others => '0');                            -- negativo: ReLU
    elsif acc(ACC_BIT - 2 downto ALTO) /= 0 then
      h <= (others => '1');                            -- troppo grande: 255
    else
      h <= unsigned(acc(ALTO - 1 downto SHIFT));       -- bit 13..6 = acc1 >> 6
    end if;
  end process;

end architecture rtl;
