<script lang="ts">
  import DownloadButtons from "./DownloadButtons.svelte";
  import Logo from "./Logo.svelte";
</script>

<section id="home" class="hero-section">
  <div class="hero-shell">
    <div class="brand-row fade-in">
      <span class="brand-logo"><Logo /></span>
      <span>Plebeian</span>
    </div>

    <h1 class="hero-title fade-in" style="animation-delay: 60ms;">
      A beautiful client for <span>Plex &amp; Jellyfin</span>
    </h1>
    <p class="hero-description fade-in" style="animation-delay: 120ms;">
      Stream your media library with HDR, Dolby Vision, offline downloads, and an experience built for every
      screen.
    </p>

    <div id="download" class="download-area fade-in" style="animation-delay: 180ms;">
      <DownloadButtons />
    </div>
  </div>
</section>

<style>
  .hero-section {
    overflow-x: clip;
    padding-inline: var(--page-gutter);
  }

  .hero-shell {
    width: min(100%, var(--page-width));
    margin-inline: auto;
    padding-block: clamp(3rem, 8vw, 7rem) clamp(5rem, 10vw, 9rem);
  }

  .brand-row {
    display: flex;
    align-items: center;
    gap: 0.75rem;
    margin-bottom: clamp(2rem, 5vw, 3rem);
    font-family: var(--font-display);
    font-size: 1.125rem;
    font-weight: 700;
  }

  .brand-logo :global(img) {
    width: 2.25rem;
    height: 2.25rem;
  }

  .hero-title {
    max-width: 10ch;
    font-family: var(--font-display);
    font-size: clamp(3rem, 10vw, 5.75rem);
    font-weight: 700;
    letter-spacing: -0.055em;
    line-height: 0.98;
    text-wrap: balance;
  }

  .hero-title span {
    color: var(--color-text-muted);
  }

  .hero-description {
    max-width: 31rem;
    margin-top: 1.5rem;
    color: var(--color-text-muted);
    font-size: clamp(1rem, 2vw, 1.125rem);
    line-height: 1.65;
  }

  .download-area {
    margin-top: 2rem;
    scroll-margin-top: 2rem;
  }

  .fade-in {
    animation: fade-in-up var(--motion-expressive) var(--ease-standard) both;
  }
</style>
