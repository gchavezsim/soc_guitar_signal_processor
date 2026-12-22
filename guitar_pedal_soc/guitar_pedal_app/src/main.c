#include <stdio.h>
#include "platform.h"
#include "xil_printf.h"
#include "xil_io.h"
#include "xparameters.h"
#include "xiicps.h"
#include "xgpio.h"
#include "sleep.h"

#define SSM2603_I2C_ADDR     0x1AU
#define SSM2603_I2C_SCLK_HZ  100000U
#define GPIO_SW_CHANNEL      1U
#define GPIO_SW_MASK         0x0FU

/* AXI GPIO register offsets */
#define XGPIO_DATA_OFFSET    0x0000U
#define XGPIO_TRI_OFFSET     0x0004U
#define XGPIO_DATA2_OFFSET   0x0008U
#define XGPIO_TRI2_OFFSET    0x000CU

/* SSM2603 7-bit Register Addresses */
#define SSM2603_REG_LLIN     0x00U
#define SSM2603_REG_RLIN     0x01U
#define SSM2603_REG_LHP      0x02U
#define SSM2603_REG_RHP      0x03U
#define SSM2603_REG_APATH    0x04U
#define SSM2603_REG_DPATH    0x05U
#define SSM2603_REG_PWR      0x06U
#define SSM2603_REG_IFACE    0x07U
#define SSM2603_REG_SRATE    0x08U
#define SSM2603_REG_ACTIVE   0x09U

static XIicPs IicPs;
static XGpio  GpioSw;

static void dump_gpio_registers(const char *tag)
{
    u32 base = XPAR_XGPIO_0_BASEADDR;
    u32 raw_data = Xil_In32(base + XGPIO_DATA_OFFSET);
    u32 raw_tri  = Xil_In32(base + XGPIO_TRI_OFFSET);
    u32 discrete = XGpio_DiscreteRead(&GpioSw, GPIO_SW_CHANNEL);

    xil_printf("[%s] AXI_GPIO_0 (0x%08X): DATA=0x%08X (sw=0x%X) | TRI=0x%08X | DiscreteRead=0x%X\r\n",
               tag,
               (unsigned int)base,
               (unsigned int)raw_data,
               (unsigned int)(raw_data & GPIO_SW_MASK),
               (unsigned int)raw_tri,
               (unsigned int)(discrete & GPIO_SW_MASK));

#if defined(XPAR_XGPIO_0_IS_DUAL) && (XPAR_XGPIO_0_IS_DUAL == 1)
    xil_printf("       Dual Ch2: DATA2=0x%08X | TRI2=0x%08X\r\n",
               (unsigned int)Xil_In32(base + XGPIO_DATA2_OFFSET),
               (unsigned int)Xil_In32(base + XGPIO_TRI2_OFFSET));
#endif
}

static int ssm2603_write_reg(XIicPs *iic_ptr, u8 reg_addr, u16 reg_val)
{
    u8 tx_buf[2];
    s32 status;

    tx_buf[0] = (u8)(((reg_addr & 0x7FU) << 1) | ((reg_val >> 8) & 0x01U));
    tx_buf[1] = (u8)(reg_val & 0xFFU);

    while (XIicPs_BusIsBusy(iic_ptr)) {
    }

    status = XIicPs_MasterSendPolled(iic_ptr, tx_buf, 2, SSM2603_I2C_ADDR);
    if (status != XST_SUCCESS) {
        xil_printf("ERROR: I2C write failed (reg=0x%02X, val=0x%03X, status=%d)\r\n",
                   reg_addr, reg_val & 0x1FFU, status);
        return XST_FAILURE;
    }

    while (XIicPs_BusIsBusy(iic_ptr)) {
    }

    usleep(200);
    return XST_SUCCESS;
}

static int init_i2c0(XIicPs *iic_ptr)
{
    XIicPs_Config *cfg_ptr;
    s32 status;

    cfg_ptr = XIicPs_LookupConfig(XPAR_XIICPS_0_BASEADDR);
    if (cfg_ptr == NULL) {
        xil_printf("ERROR: XIicPs_LookupConfig failed\r\n");
        return XST_FAILURE;
    }

    status = XIicPs_CfgInitialize(iic_ptr, cfg_ptr, cfg_ptr->BaseAddress);
    if (status != XST_SUCCESS) {
        xil_printf("ERROR: XIicPs_CfgInitialize failed\r\n");
        return XST_FAILURE;
    }

    return XIicPs_SetSClk(iic_ptr, SSM2603_I2C_SCLK_HZ);
}

static int init_axi_gpio_sw(XGpio *gpio_ptr)
{
    s32 status;

    status = XGpio_Initialize(gpio_ptr, XPAR_XGPIO_0_BASEADDR);
    if (status != XST_SUCCESS) {
        xil_printf("ERROR: XGpio_Initialize failed\r\n");
        return XST_FAILURE;
    }

    XGpio_SetDataDirection(gpio_ptr, GPIO_SW_CHANNEL, GPIO_SW_MASK);
    return XST_SUCCESS;
}

static int ssm2603_configure(XIicPs *iic_ptr)
{
    int status = XST_SUCCESS;

    status |= ssm2603_write_reg(iic_ptr, SSM2603_REG_PWR,    0x000U);
    usleep(5000);
    status |= ssm2603_write_reg(iic_ptr, SSM2603_REG_LLIN,   0x017U);
    status |= ssm2603_write_reg(iic_ptr, SSM2603_REG_RLIN,   0x017U);
    status |= ssm2603_write_reg(iic_ptr, SSM2603_REG_LHP,    0x179U);
    status |= ssm2603_write_reg(iic_ptr, SSM2603_REG_RHP,    0x179U);
    status |= ssm2603_write_reg(iic_ptr, SSM2603_REG_APATH,  0x012U);
    status |= ssm2603_write_reg(iic_ptr, SSM2603_REG_DPATH,  0x000U);
    status |= ssm2603_write_reg(iic_ptr, SSM2603_REG_IFACE,  0x00AU);
    status |= ssm2603_write_reg(iic_ptr, SSM2603_REG_SRATE,  0x000U);
    status |= ssm2603_write_reg(iic_ptr, SSM2603_REG_ACTIVE, 0x001U);

    return status;
}

int main(void)
{
    u32 sw_state = 0U;
    u32 prev_sw_state = 0xFFFFFFFFU;

    init_platform();
    xil_printf("\r\n=== Zybo Z7-10 GPIO Register & Codec Debug ===\r\n");

    if (init_i2c0(&IicPs) != XST_SUCCESS) {
        cleanup_platform();
        return -1;
    }

    if (init_axi_gpio_sw(&GpioSw) != XST_SUCCESS) {
        cleanup_platform();
        return -1;
    }

    dump_gpio_registers("POST_INIT");

    if (ssm2603_configure(&IicPs) != XST_SUCCESS) {
        xil_printf("ERROR: SSM2603 init failed\r\n");
        cleanup_platform();
        return -1;
    }

    xil_printf("SSM2603 ready. Toggle switches sw[3:0] to inspect registers...\r\n");

    while (1) {
        sw_state = XGpio_DiscreteRead(&GpioSw, GPIO_SW_CHANNEL) & GPIO_SW_MASK;
        if (sw_state != prev_sw_state) {
            dump_gpio_registers("SW_CHANGE");
            xil_printf("  Decoded: sw0(en)=%u, sw1(2x)=%u, sw2(4x)=%u, sw3(8x)=%u\r\n",
                       (unsigned int)((sw_state >> 0) & 1U),
                       (unsigned int)((sw_state >> 1) & 1U),
                       (unsigned int)((sw_state >> 2) & 1U),
                       (unsigned int)((sw_state >> 3) & 1U));
            prev_sw_state = sw_state;
        }
        usleep(100000);
    }

    cleanup_platform();
    return 0;
}