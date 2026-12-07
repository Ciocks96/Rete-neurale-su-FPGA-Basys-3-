# Come caricare il progetto su Vivado

All'apertura del software è necessario effettuare **Open Project** e indicare il file `.xpr` presente nella directory `_all_project`.

È necessario verificare che l'IP **Clocking Wizard** sia correttamente importato nel progetto, poiché la frequenza di lavoro è impostata a **50 MHz**.

# Come caricare il bitstream su FPGA

Seguire i seguenti passaggi:

1. Aprire la shell di Vivado (**Vivado 2023.1 Tcl Shell**).
2. Aprire l'Hardware Manager di Vivado:

   ```tcl
   open_hw_manager
   ```

3. Aprire e collegare il servizio `hw_server` (USB-JTAG):

   ```tcl
   connect_hw_server
   ```

4. Aprire la connessione fisica verso la scheda:

   ```tcl
   open_hw_target
   ```

5. Selezionare la prima FPGA trovata nella catena JTAG:

   ```tcl
   current_hw_device [lindex [get_hw_devices] 0]
   ```

6. Indicare a Vivado il file `.bit` da caricare nella FPGA:

   ```tcl
   set_property PROGRAM.FILE {/percorso/del/file.bit} [current_hw_device]
   ```

7. Caricare il bitstream nella FPGA:

   ```tcl
   program_hw_devices [current_hw_device]
   ```
