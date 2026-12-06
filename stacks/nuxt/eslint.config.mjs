import { createConfigForNuxt } from "@nuxt/eslint-config/flat";
import prettier from "eslint-config-prettier";

export default createConfigForNuxt().append(
  { ignores: ["playwright-report/**", "test-results/**"] },
  prettier,
  {
    rules: {
      // Section components use single-word names (e.g. Footer, Profile).
      "vue/multi-word-component-names": "off",
    },
  }
);
