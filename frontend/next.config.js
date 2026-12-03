/** @type {import('next').NextConfig} */
const nextConfig = {
  async rewrites() {
    return [
      {
        source: '/api/:path*',
        destination: 'http://127.0.0.1:8600/api/:path*',
      },
      {
        source: '/events',
        destination: 'http://127.0.0.1:8600/events',
      },
    ];
  },
};

module.exports = nextConfig;