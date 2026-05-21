import type { Config } from 'tailwindcss';

export default {
  content: ['./index.html', './src/**/*.{ts,tsx}'],
  theme: {
    extend: {
      colors: {
        navy: {
          900: '#0D1B2A',
          800: '#1F3864',
          700: '#2D4A7A',
          600: '#3A5F99',
        },
        gold: { DEFAULT: '#C9A84C', light: '#E2C36A' },
      },
      fontFamily: { sans: ['Inter', 'sans-serif'] },
    },
  },
  plugins: [],
} satisfies Config;
