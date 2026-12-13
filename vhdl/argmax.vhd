-- Argmax: analizza i 10 punteggi acc(0..9) dei neuroni del layer 2 (acc2, 18 bit signed) e fornisce la 
-- predizione del digit (0..9) -> a parit�, vince l'indice pi� basso (come in Python)
--
-- Blocco puramente combinatorio e fatto ad ALBERO -> non serve clock
--
--   livello 1:  (0,1) (2,3) (4,5) (6,7) (8,9)     10 -> 5 vincitori
--   livello 2:  (A,B) (C,D)  E passa               5 -> 3 
--   livello 3:  (AB,CD)      E passa               3 -> 2
--   livello 4:  (ABCD, E)                          2 -> 1  = la cifra
--
-- Ogni confronto ha a sinistra il candidato con l'indice pi� basso e sceglie
-- quello di destra solo se � STRETTAMENTE pi� grande: cos� a parit� resta
-- sempre l'indice pi� basso.
-- Un albero fa 4 confronti in fila invece dei 9 di una catena (0 contro 1,
-- il vincitore contro 2, ...): il percorso � pi� corto e regge meglio i 50 MHz.
--
-- Ingresso: il punteggio della cifra c occupa i bit 18c+17 .. 18c.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.rete_pkg.all;  -- generato da Python in esporta.pys

entity argmax is
  port (
    punteggi : in  std_logic_vector(N_OUT * ACC_BIT - 1 downto 0);  -- 10 nodi * 18 bit signed  
    cifra : out unsigned(3 downto 0)
  );
end entity argmax;

architecture albero of argmax is

  subtype valore_t is signed(ACC_BIT - 1 downto 0);
  type valori_t is array (natural range <>) of valore_t;
  type indici_t is array (natural range <>) of integer range 0 to N_OUT - 1;

  -- confronto tra 2 candidati: (va, ia) a sinistra, (vb, ib) a destra
  procedure confronta (va : in valore_t; ia : in integer;
                       vb : in valore_t; ib : in integer;
                       variable v : out valore_t; variable i : out integer) is
  begin
    if vb > va then -- destra vince solo se strettamente pi� grande
      v := vb;  i := ib;
    else
      v := va;  i := ia;
    end if;
  end procedure;

begin

  process (punteggi)
    -- variabili si aggiornano istantaneamente 
    variable p : valori_t(0 to 9);
    variable v1 : valori_t(0 to 4);
    variable i1 : indici_t(0 to 4);
    variable v2 : valori_t(0 to 2);
    variable i2 : indici_t(0 to 2);
    variable v3 : valori_t(0 to 1);
    variable i3 : indici_t(0 to 1);
    variable v4 : valore_t;
    variable i4 : integer range 0 to N_OUT - 1;  -- predizione
    begin
    -- organizzazione dei confronti su pi� livelli -> riduzione ritardo combinatorio
    for c in 0 to 9 loop
      p(c) := signed(punteggi(ACC_BIT * c + ACC_BIT - 1 downto ACC_BIT * c));  -- 10 porzioni di 18 bit signed
    end loop;
    
    -- livello 1: 10 -> 5
    for k in 0 to 4 loop
      confronta(p(2 * k), 2 * k, p(2 * k + 1), 2 * k + 1, v1(k), i1(k));
    end loop;
    
    -- livello 2: 5 -> 3
    confronta(v1(0), i1(0), v1(1), i1(1), v2(0), i2(0));
    confronta(v1(2), i1(2), v1(3), i1(3), v2(1), i2(1));
    v2(2) := v1(4);  i2(2) := i1(4);
    
    -- livello 3: 3 -> 2
    confronta(v2(0), i2(0), v2(1), i2(1), v3(0), i3(0));
    v3(1) := v2(2);  i3(1) := i2(2);
    
    -- livello 4: 2 -> 1
    confronta(v3(0), i3(0), v3(1), i3(1), v4, i4);
    
    cifra <= to_unsigned(i4, 4);
  end process;

end architecture albero;
