/******************************************************************************
 * Kiem tra IP bo loc FIR 8 he so (FIR_0) qua bus AXI4-Lite
 *
 * Bang thanh ghi cua IP (offset so voi dia chi goc):
 *   0x04 : doc  -> bit0 = done (FIR da tinh xong)
 *          ghi 1 -> xoa co done
 *   0x08 : ghi mau vao x[n] (16 bit co dau) -> FIR tu dong tinh 1 lan
 *   0x0C : doc ket qua y[n] (16 bit co dau)
 *   0x10 .. 0x2C : 8 he so h0..h7 (16 bit co dau, dinh dang Q15)
 *
 * Cong thuc: y[n] = ( h0*x[n] + h1*x[n-1] + ... + h7*x[n-7] ) >> 15
 ******************************************************************************/
#include "platform.h"
#include "xil_printf.h"
#include "xparameters.h"
#include "xil_io.h"

#define FIR_BASE    XPAR_FIRR_0_S00_AXI_BASEADDR   /* kiem tra ten trong xparameters.h */

#define REG_STATUS  0x04
#define REG_DATA_IN 0x08
#define REG_RESULT  0x0C
#define REG_COEF0   0x10
#define REG_COEF1   0x14
#define REG_COEF2   0x18
#define REG_COEF3   0x1C
#define REG_COEF4   0x20
#define REG_COEF5   0x24
#define REG_COEF6   0x28
#define REG_COEF7   0x3C


/* He so Q15: 4096 = 0.125 -> bo loc trung binh cong 8 mau */
short h[8] = {4096, 4096, 4096, 4096, 4096, 4096, 4096, 4096};

/* Tin hieu vao: 8 mau 1000, 4 mau -2000, 4 mau 0 */
short x[16] = {1000, 1000, 1000, 1000, 1000, 1000, 1000, 1000,
               -2000, -2000, -2000, -2000, 0, 0, 0, 0};

/* ---------- Ham dieu khien IP ---------- */

/* Nap 8 he so vao IP */
void fir_load_coef(void)
{
    for (int i = 0; i < 8; i++)
        Xil_Out32(FIR_BASE + REG_COEF0 + i * 4, (u32)h[i]);
}

/* Dua 1 mau vao IP, cho tinh xong, tra ve ket qua */
int fir_hw(short sample)
{
    int timeout = 1000;

    Xil_Out32(FIR_BASE + REG_STATUS, 1);              /* xoa co done      */
    Xil_Out32(FIR_BASE + REG_DATA_IN, (u32)sample);   /* ghi mau -> chay  */

    while ((Xil_In32(FIR_BASE + REG_STATUS) & 1) == 0) {  /* cho done = 1 */
        if (--timeout == 0) {
            xil_printf("Loi: FIR khong bao done!\r\n");
            return 0;
        }
    }
    return (int)(s32)Xil_In32(FIR_BASE + REG_RESULT); /* doc ket qua      */
}

/* ---------- Tinh bang phan mem de so sanh ---------- */
short delay[8] = {0};

int fir_sw(short sample)
{
    long long acc = 0;

    for (int i = 7; i > 0; i--)       /* dich duong tre */
        delay[i] = delay[i - 1];
    delay[0] = sample;

    for (int i = 0; i < 8; i++)       /* nhan - cong don */
        acc += (long long)h[i] * delay[i];

    acc = acc >> 15;                  /* chia 32768 (Q15) */

    if (acc >  32767) acc =  32767;   /* bao hoa */
    if (acc < -32768) acc = -32768;
    return (int)acc;
}

/* ---------- Chuong trinh chinh ---------- */
int main()
{
    int y_hw, y_sw, errors = 0;

    init_platform();
    xil_printf("\r\n===== KIEM TRA IP FIR =====\r\n");

    fir_load_coef();
    xil_printf("Da nap 8 he so = 4096 (0.125) -> loc trung binh 8 mau\r\n\r\n");

    xil_printf(" n |     x |  y (IP) | y (PM) | KQ\r\n");
    xil_printf("---+-------+---------+--------+----\r\n");

    for (int n = 0; n < 16; n++) {
        y_hw = fir_hw(x[n]);
        y_sw = fir_sw(x[n]);

        xil_printf("%2d | %5d | %7d | %6d | %s\r\n",
        		n, x[n], y_hw, y_sw, (y_hw == y_sw) ? "OK" : "SAI");

        		        if (y_hw != y_sw)
        		            errors++;
        		    }

        		    if (errors == 0)
        		        xil_printf("\r\n=> IP FIR HOAT DONG DUNG (16/16 mau khop)\r\n");
        		    else
        		        xil_printf("\r\n=> CO %d MAU SAI\r\n", errors);

        		    cleanup_platform();
        		    return 0;
