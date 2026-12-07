-- MAC (multiply-accumulate): un neurone, un prodotto per ciclo di clock.
--
--   carica = '1'  ->  acc <- bias                     (inizio di un neurone)
--   somma  = '1'  ->  acc <- acc + ingresso * peso    (un ingresso per ciclo)
--   altrimenti    ->  acc resta com'è
--
-- Lo stesso MAC serve per i due strati:
--   strato 1: ingresso = pixel (4 bit, con 4 zeri davanti), 64 cicli
--   strato 2: ingresso = h     (8 bit),                      16 cicli
-- Per questo l'ingresso è a 8 bit senza segno e l'accumulatore a 18 bit,
-- quanto serve allo strato 2 nel caso peggiore.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.rete_pkg.all;

entity mac is
  port (
    clk      : in  std_logic;
    carica   : in  std_logic;
    somma    : in  std_logic;
    ingresso : in  unsigned(H_BIT - 1 downto 0);     -- 0..255, senza segno
    peso     : in  signed(PESO_BIT - 1 downto 0);    -- -128..127
    bias     : in  signed(ACC_BIT - 1 downto 0);
    acc      : out signed(ACC_BIT - 1 downto 0)
  );
end entity mac;

architecture rtl of mac is
  -- Prodotto: l'ingresso diventa con segno aggiungendo uno 0 davanti (9 bit),
  -- 9 bit x 8 bit = 17 bit con segno.
  signal prodotto : signed(H_BIT + PESO_BIT downto 0);
  signal acc_r    : signed(ACC_BIT - 1 downto 0) := (others => '0');
begin

  prodotto <= signed('0' & ingresso) * peso;

  process (clk)
  begin
    if rising_edge(clk) then
      if carica = '1' then
        acc_r <= bias;
      elsif somma = '1' then
        acc_r <= acc_r + resize(prodotto, ACC_BIT);
      end if;
    end if;
  end process;

  acc <= acc_r;

end architecture rtl;
