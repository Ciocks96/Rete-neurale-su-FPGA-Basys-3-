library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.rete_pkg.all;

entity tb_argmax is
end entity tb_argmax;

architecture sim of tb_argmax is

  type punti_t is array (0 to 9) of integer;
  type caso_t is record
    p : punti_t;  -- ogni caso ha un vettore di punteggi 
    atteso : integer;
  end record;
  type casi_t is array (natural range <>) of caso_t;

  -- range di rappresentazione 18 bit signed
  constant MIN : integer := -131072;  -- il pi� piccolo con 18 bit
  constant MAX : integer :=  131071;  -- il pi� grande con 18 bit

  constant CASI : casi_t := (
    -- 1. punteggi veri: righe 1, 2 e 3 di vettori_test.txt
    ((  711, -1696,  3377,  1653, -7087, -2708,  -622, -1192, -2688, -1234), 2),
    (( 6323, -4659, -4372, -6151, -4034,  -541,  1741, -3558,  -711,  -427), 0),
    ((-2487, -2311,-10720,-12992,  7593, -7226,   944,  -241,   614, -3715), 4),
    -- 2. il massimo in ogni posizione (le altre a 0)
    ((    1,     0,     0,     0,     0,     0,     0,     0,     0,     0), 0),
    ((    0,     1,     0,     0,     0,     0,     0,     0,     0,     0), 1),
    ((    0,     0,     1,     0,     0,     0,     0,     0,     0,     0), 2),
    ((    0,     0,     0,     1,     0,     0,     0,     0,     0,     0), 3),
    ((    0,     0,     0,     0,     1,     0,     0,     0,     0,     0), 4),
    ((    0,     0,     0,     0,     0,     1,     0,     0,     0,     0), 5),
    ((    0,     0,     0,     0,     0,     0,     1,     0,     0,     0), 6),
    ((    0,     0,     0,     0,     0,     0,     0,     1,     0,     0), 7),
    ((    0,     0,     0,     0,     0,     0,     0,     0,     1,     0), 8),
    ((    0,     0,     0,     0,     0,     0,     0,     0,     0,     1), 9),
    -- 3. caso parit�: deve vincere l'indice pi� basso
    ((    5,     5,     5,     5,     5,     5,     5,     5,     5,     5), 0),   -- tutti uguali
    ((    0,     0,     0,     0,     0,     0,     0,     0,     7,     7), 8),   -- stessa coppia
    ((    0,     0,     0,     7,     0,     0,     0,     7,     0,     0), 3),   -- coppie diverse
    ((    0,     7,     0,     0,     0,     0,     0,     0,     0,     7), 1),   -- 9 arriva dall'ultimo livello
    ((    0,     0,     0,     0,     0,     0,     7,     7,     7,     7), 6),
    -- 4. tutti negativi: vince il meno negativo
    ((  -50,   -40,   -30,   -20,   -10,   -20,   -30,   -40,   -50,   -60), 4),
    -- 5. valori estremi e controllo segno
    ((  MIN,   MIN,   MIN,   MIN,   MIN,   MIN,   MIN,   MIN,   MIN,   MAX), 9),
    ((  MAX,   MAX,   MIN,   MIN,   MIN,   MIN,   MIN,   MIN,   MIN,   MIN), 0),
    ((   -1,   MIN,   MIN,   MIN,   MIN,   MIN,   MIN,   MIN,   MIN,     0), 9)    -- segno: 0 > -1
  );

  signal punteggi : std_logic_vector(N_OUT * ACC_BIT - 1 downto 0) := (others => '0');
  signal cifra : unsigned(3 downto 0);

begin

  uut : entity work.argmax  -- istanza di argmax
    port map (punteggi => punteggi, cifra => cifra);

  process
    variable errori : integer := 0;
  begin
    for i in CASI'range loop  -- scorri tutti i casi
      for c in 0 to 9 loop
        -- prendo i 10 interi del caso i, li converto in 18 bit signed e li impacchetto nei 180 bit di punteggi 
        punteggi(ACC_BIT * c + ACC_BIT - 1 downto ACC_BIT * c) <=
          std_logic_vector(to_signed(CASI(i).p(c), ACC_BIT));
      end loop;
      wait for 1 ns;
      if to_integer(cifra) /= CASI(i).atteso then
        report "caso " & integer'image(i) & ": atteso " & integer'image(CASI(i).atteso) &
               ", ottenuto " & integer'image(to_integer(cifra))
          severity error;
        errori := errori + 1;
      end if;
    end loop;

    report "fine simulazione: " & integer'image(CASI'length) & " casi, " &
           integer'image(errori) & " errori";
    wait;
  end process;

end architecture sim;
