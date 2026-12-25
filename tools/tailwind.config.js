// تنسيق الموقع: يُبنى مرة وقت النشر (deploy_pwa.yml) بدل ما يبنيه متصفح كل زائر.
// يدوياً: npx tailwindcss@3.4.17 -c tools/tailwind.config.js -i tools/tailwind.css -o styles.css --minify
module.exports = {
  content: ['./index.html', './landing.html'],
  theme: {
    extend: {
      colors: {
        parchment: '#FAF7F0',
        cream: '#F3EFE6',
        emerald: { deep: '#1B5E4A', dark: '#144839', soft: '#E8F2EE' },
        gold: { muted: '#C5A059', light: '#F7F1E3', dark: '#9C7B37' },
        ink: '#1F2D27',
        muted: '#5F7069'
      },
      fontFamily: {
        ui: ['Cairo', 'Tahoma', 'Arial', 'sans-serif'],
        mushaf: ['Amiri', 'Traditional Arabic', 'Times New Roman', 'serif']
      }
    }
  }
};
