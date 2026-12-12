/* ---------------------------------------------------------------------------
 * demo.c -- Bare-metal demo program for the rv32i_pipeline SoC (Arty A7).
 *
 * Exercises real compiled code (function calls, stack, loops, libgcc soft
 * multiply/divide) and the MMIO peripherals:
 *   - prints a banner, the first primes (sieve), Fibonacci numbers and a
 *     checksum over UART (115200 8-N-1 on hardware),
 *   - shows a counter on the 4 user LEDs,
 *   - reads the MMIO cycle counter to report its own run time,
 *   - returns 0 if all self-checks pass -> crt0 writes TOHOST=1 (green LED).
 * ------------------------------------------------------------------------- */
#include <stdint.h>

#define MMIO(a)  (*(volatile uint32_t *)(a))
#define LED      MMIO(0x80000000u)
#define UART     MMIO(0x80000004u)
#define CYCLE    MMIO(0x8000000Cu)

static void uart_putc(char c) {
    while (UART & 1u) { }          /* wait while the transmitter is busy */
    UART = (uint32_t)(uint8_t)c;
}
static void uart_puts(const char *s) { while (*s) uart_putc(*s++); }
static void uart_putu(uint32_t v) {
    char buf[11];
    int i = 0;
    do { buf[i++] = (char)('0' + v % 10u); v /= 10u; } while (v);   /* libgcc __udivsi3/__umodsi3 */
    while (i) uart_putc(buf[--i]);
}

#define NPRIME 50
static uint8_t composite[NPRIME + 1];

int main(void) {
    int errors = 0;
    uint32_t t0 = CYCLE;
    uart_puts("RV32I 5-stage pipeline: hello from Arty A7\r\n");

    /* Sieve of Eratosthenes */
    uart_puts("primes:");
    uint32_t nprimes = 0, psum = 0;
    for (uint32_t i = 2; i <= NPRIME; i++) {
        if (!composite[i]) {
            nprimes++; psum += i;
            uart_putc(' '); uart_putu(i);
            for (uint32_t j = i * i; j <= NPRIME; j += i) composite[j] = 1;  /* __mulsi3 */
        }
    }
    uart_puts("\r\n");
    if (nprimes != 15 || psum != 328) errors++;

    /* Fibonacci */
    uart_puts("fib:");
    uint32_t a = 0, b = 1;
    for (int k = 0; k < 12; k++) {
        uart_putc(' '); uart_putu(a);
        uint32_t t = a + b; a = b; b = t;
        LED = (uint32_t)k & 0xFu;
    }
    uart_puts("\r\n");
    if (a != 144) errors++;

    /* signed arithmetic / shifts / division sanity */
    volatile int32_t x = -1234567;
    if ((x / 7) != -176366 || (x % 7) != -5 || (x >> 3) != -154321) errors++;
    if ((uint32_t)x * 3u != 0xFFC77C6Bu) errors++;   /* -3703701 mod 2^32 */

    uint32_t dt = CYCLE - t0;
    uart_puts("cycles: "); uart_putu(dt);
    uart_puts(errors ? "\r\nRESULT: FAIL\r\n" : "\r\nRESULT: PASS\r\n");
    LED = errors ? 0x9u : 0xFu;
    return errors;
}
