
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_FIR_AXI is
end tb_FIR_AXI;

architecture Behavioral of tb_FIR_AXI is

    -- AXI configuration
    constant DATA_WIDTH : integer := 32;
    constant ADDR_WIDTH : integer := 6;

    -- Clock and Reset
    signal clk    : std_logic := '0';
    signal rst_n  : std_logic := '0';

    -- AXI Write Address Channel
    signal awaddr  : std_logic_vector(ADDR_WIDTH-1 downto 0) := (others => '0');
    signal awprot  : std_logic_vector(2 downto 0) := (others => '0');
    signal awvalid : std_logic := '0';
    signal awready : std_logic;

    -- AXI Write Data Channel
    signal wdata  : std_logic_vector(DATA_WIDTH-1 downto 0) := (others => '0');
    signal wstrb  : std_logic_vector(3 downto 0) := "1111";
    signal wvalid : std_logic := '0';
    signal wready : std_logic;

    -- AXI Write Response Channel
    signal bresp  : std_logic_vector(1 downto 0);
    signal bvalid : std_logic;
    signal bready : std_logic := '0';

    -- AXI Read Address Channel
    signal araddr  : std_logic_vector(ADDR_WIDTH-1 downto 0) := (others => '0');
    signal arprot  : std_logic_vector(2 downto 0) := (others => '0');
    signal arvalid : std_logic := '0';
    signal arready : std_logic;

    -- AXI Read Data Channel
    signal rdata  : std_logic_vector(DATA_WIDTH-1 downto 0);
    signal rresp  : std_logic_vector(1 downto 0);
    signal rvalid : std_logic;
    signal rready : std_logic := '0';

begin

    -- Clock generation: 100 MHz
    clk <= not clk after 5 ns;

    -- DUT: FIR IP
    DUT : entity work.FIR_v1_0
        generic map (
            C_S00_AXI_DATA_WIDTH => DATA_WIDTH,
            C_S00_AXI_ADDR_WIDTH => ADDR_WIDTH
        )
        port map (
            s00_axi_aclk    => clk,
            s00_axi_aresetn => rst_n,

            s00_axi_awaddr  => awaddr,
            s00_axi_awprot  => awprot,
            s00_axi_awvalid => awvalid,
            s00_axi_awready => awready,

            s00_axi_wdata   => wdata,
            s00_axi_wstrb   => wstrb,
            s00_axi_wvalid  => wvalid,
            s00_axi_wready  => wready,

            s00_axi_bresp   => bresp,
            s00_axi_bvalid  => bvalid,
            s00_axi_bready  => bready,

            s00_axi_araddr  => araddr,
            s00_axi_arprot  => arprot,
            s00_axi_arvalid => arvalid,
            s00_axi_arready => arready,

            s00_axi_rdata   => rdata,
            s00_axi_rresp   => rresp,
            s00_axi_rvalid  => rvalid,
            s00_axi_rready  => rready
        );

    -- Test process
    STIM_PROC : process

        variable read_value : std_logic_vector(31 downto 0);

        ------------------------------------------------
        -- AXI WRITE PROCEDURE
        ------------------------------------------------
        procedure axi_write(
            constant addr : in std_logic_vector(5 downto 0);
            constant data : in std_logic_vector(31 downto 0)
        ) is
        begin

            wait until falling_edge(clk);

            awaddr  <= addr;
            wdata   <= data;
            wstrb   <= "1111";
            awvalid <= '1';
            wvalid  <= '1';

            -- Wait until slave asserts READY
            loop
                wait until rising_edge(clk);
                wait for 1 ns;

                exit when awready = '1' and wready = '1';
            end loop;

            -- Complete write transaction
            wait until rising_edge(clk);
            wait for 1 ns;

            wait until falling_edge(clk);

            awvalid <= '0';
            wvalid  <= '0';
            bready  <= '1';

            -- Accept write response
            wait until rising_edge(clk);
            wait for 1 ns;

            assert bresp = "00"
                report "AXI WRITE ERROR"
                severity error;

            wait until falling_edge(clk);
            bready <= '0';

        end procedure;

        ------------------------------------------------
        -- AXI READ PROCEDURE
        ------------------------------------------------
        procedure axi_read(
            constant addr : in std_logic_vector(5 downto 0);
            variable data : out std_logic_vector(31 downto 0)
        ) is
        begin

            wait until falling_edge(clk);

            araddr  <= addr;
            arvalid <= '1';

            -- Wait until slave accepts read address
            loop
                wait until rising_edge(clk);
                wait for 1 ns;

                exit when arready = '1';
            end loop;

            -- Wait for read response
            wait until rising_edge(clk);
            wait for 1 ns;

            data := rdata;

            assert rvalid = '1'
                report "AXI READ ERROR: RVALID is not HIGH"
                severity error;

            wait until falling_edge(clk);

            arvalid <= '0';
            rready  <= '1';

            wait until rising_edge(clk);
            wait for 1 ns;

            wait until falling_edge(clk);
            rready <= '0';

        end procedure;

    begin

        ------------------------------------------------
        -- TEST 1: RESET
        ------------------------------------------------

        report "TEST 1: RESET FIR IP";

        rst_n <= '0';

        for i in 1 to 5 loop
            wait until rising_edge(clk);
        end loop;

        wait until falling_edge(clk);
        rst_n <= '1';

        for i in 1 to 3 loop
            wait until rising_edge(clk);
        end loop;

        ------------------------------------------------
        -- TEST 2: WRITE FIR COEFFICIENTS
        ------------------------------------------------

        report "TEST 2: WRITE FIR COEFFICIENTS";

        -- coef0 = 16384 = 0.5 in Q1.15
        axi_write("010000", x"00004000");

        -- coef1 ... coef7 = 0
        axi_write("010100", x"00000000");
        axi_write("011000", x"00000000");
        axi_write("011100", x"00000000");
        axi_write("100000", x"00000000");
        axi_write("100100", x"00000000");
        axi_write("101000", x"00000000");
        axi_write("101100", x"00000000");

        ------------------------------------------------
        -- TEST 3: INPUT DATA = 1000
        ------------------------------------------------

        report "TEST 3: INPUT DATA = 1000";

        axi_write("001000", x"000003E8");

        -- Wait for FIR calculation
        for i in 1 to 6 loop
            wait until rising_edge(clk);
        end loop;

        ------------------------------------------------
        -- TEST 4: READ DONE STATUS
        ------------------------------------------------

        report "TEST 4: READ FIR DONE";

        axi_read("000100", read_value);

        assert read_value(0) = '1'
            report "ERROR: FIR DONE IS NOT HIGH"
            severity error;

        ------------------------------------------------
        -- TEST 5: READ FIR RESULT
        ------------------------------------------------

        report "TEST 5: READ FIR RESULT";

        axi_read("001100", read_value);

        assert signed(read_value(15 downto 0))
               = to_signed(500, 16)
            report "ERROR: FIR OUTPUT IS NOT 500"
            severity error;

        report "TEST 5 PASSED: OUTPUT = 500"
            severity note;

        ------------------------------------------------
        -- TEST 6: NEGATIVE INPUT DATA = -1000
        ------------------------------------------------

        report "TEST 6: NEGATIVE INPUT DATA = -1000";

        -- Clear DONE flag
        axi_write("000100", x"00000001");

        -- Input -1000 (16-bit two's complement)
        axi_write("001000", x"FFFFFC18");

        for i in 1 to 6 loop
            wait until rising_edge(clk);
        end loop;

        axi_read("001100", read_value);

        assert signed(read_value(15 downto 0))
               = to_signed(-500, 16)
            report "ERROR: NEGATIVE FIR OUTPUT IS NOT -500"
            severity error;

        report "TEST 6 PASSED: OUTPUT = -500"
            severity note;

        ------------------------------------------------
        -- FINISH
        ------------------------------------------------

        report "================================";
        report "ALL FIR AXI TESTS PASSED!";
        report "================================";

        wait;

    end process;

end Behavioral;
