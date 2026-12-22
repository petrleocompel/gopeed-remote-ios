// @ts-check
import { defineConfig } from 'astro/config';
import starlight from '@astrojs/starlight';

export default defineConfig({
  site: 'https://petrleocompel.github.io',
  base: '/gopeed-remote-ios',
  integrations: [
    starlight({
      title: 'Gopeed Remote',
      description:
        'Native iOS & iPadOS remote controller for your self-hosted Gopeed server.',
      social: [
        {
          icon: 'github',
          label: 'GitHub',
          href: 'https://github.com/petrleocompel/gopeed-remote-ios',
        },
      ],
      customCss: ['./src/styles/custom.css'],
      sidebar: [
        {
          label: 'Getting Started',
          items: [{ label: 'Connect to Gopeed', slug: 'getting-started/connect' }],
        },
        {
          label: 'Guides',
          items: [
            { label: 'Features', slug: 'guides/features' },
            { label: 'Development', slug: 'guides/development' },
          ],
        },
        {
          label: 'Reference',
          items: [
            { label: 'API Coverage', slug: 'reference/api-coverage' },
            { label: 'Troubleshooting', slug: 'reference/troubleshooting' },
          ],
        },
        {
          label: 'Legal',
          items: [{ label: 'Privacy Policy', slug: 'privacy' }],
        },
      ],
    }),
  ],
});
