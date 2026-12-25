// The site's starting content. Without Firebase the site shows it directly (src/lib/built-in.ts), projects included.
// `npm run setup` loads it once into an empty Firebase project, where projects start as DRAFTS. No clients, figures, testimonials or store links are invented.

/** Shown on the public site. Leave a value empty to hide it. WhatsApp: digits only, with the country code. */
export const contact = {
  email: "",
  whatsapp: "",
  linkedin: "https://www.linkedin.com/in/eslam-hessen-67b553180/",
};

export const siteText = {
  en: {
    site_name: "ESLAM HESSEN",
    professional_title: "Mobile App & Business Software Developer",
    tagline: "Building Digital Solutions That Move Businesses Forward.",
    hero_headline: "Turning Business Ideas Into Powerful Digital Solutions.",
    hero_description: "I help businesses transform their ideas and operational challenges into practical digital solutions through custom mobile applications, business management systems, and modern software technologies.",
    home_intro: "I work directly with companies as an independent software developer, under a professional contract. You speak with the person who designs, builds and maintains your software, from the first conversation to the version your team uses every day.",
    about_introduction: "I am Eslam Hessen, an independent developer of mobile applications and business software. I work with companies in Egypt, Saudi Arabia, the UAE and beyond.",
    about_background: "My work centres on software for daily operations: the quotations, approvals, stock movements and reports that keep a company running. I build for the people who do that work, in Arabic and in English.",
    about_philosophy: "Software should follow the way a business works, not the other way round. I start from the process, keep each screen to what its user needs, and prefer a small release that gets used over a large one that waits.",
    about_expertise: "I build cross-platform mobile applications with Flutter and Dart, connect them to cloud services and APIs, and design the data structures and permissions that business systems depend on.",
    about_business: "Every engagement is agreed in writing before development starts: what will be built, in which stages, and what each stage delivers. You see working software throughout, and maintenance is arranged as part of the agreement.",
    process: [
      {
        title: "Understand",
        text: "We map the process as it runs today and agree on the problem worth solving first.",
      },
      {
        title: "Define",
        text: "Scope, stages and responsibilities are written down and signed before any code.",
      },
      {
        title: "Design",
        text: "You review the main screens and flows while changes are still quick to make.",
      },
      { title: "Build", text: "Development runs in short stages, each ending with a version you can try." },
      {
        title: "Launch and support",
        text: "Release, handover to your team, then maintenance under the agreed terms.",
      },
    ],
    highlights: [
      "Direct contact with the developer",
      "Arabic and English interfaces",
      "Written scope and professional contract",
    ],
    availability_note: "",
    seo_title: "Eslam Hessen, Mobile App & Business Software Developer",
    seo_description: "Independent developer building custom mobile applications and business management systems for companies in Egypt, Saudi Arabia, the UAE and worldwide.",
    footer_text: "Custom software for companies, developed under professional contracts.",
    maintenance_message: "The site is being updated and will be back shortly.",
  },
  ar: {
    site_name: "ESLAM HESSEN",
    professional_title: "مطوّر تطبيقات موبايل وبرمجيات أعمال",
    tagline: "نبني حلولًا رقمية تدفع الأعمال إلى الأمام.",
    hero_headline: "نحوّل أفكار الأعمال إلى حلول رقمية قوية.",
    hero_description: "أساعد الشركات على تحويل أفكارها وتحدياتها التشغيلية إلى حلول رقمية عملية، من خلال تطبيقات موبايل مخصصة وأنظمة لإدارة الأعمال وتقنيات برمجية حديثة.",
    home_intro: "أعمل مع الشركات مباشرةً كمطوّر برمجيات مستقل وبعقود مهنية. تتواصل مع الشخص الذي يصمّم برنامجك ويبنيه ويتولى صيانته، من أول محادثة حتى النسخة التي يستخدمها فريقك كل يوم.",
    about_introduction: "أنا إسلام، مطوّر مستقل لتطبيقات الموبايل وبرمجيات الأعمال. أعمل مع شركات في مصر والسعودية والإمارات وخارجها.",
    about_background: "يتركّز عملي على برمجيات التشغيل اليومي: عروض الأسعار والموافقات وحركة المخزون والتقارير التي تُبقي الشركة تعمل. أبني للأشخاص الذين يؤدون هذا العمل، بالعربية والإنجليزية.",
    about_philosophy: "على البرنامج أن يتبع طريقة عمل الشركة، لا العكس. أبدأ من سير العمل، وأُبقي كل شاشة على قدر ما يحتاجه مستخدمها، وأفضّل إصدارًا صغيرًا يُستخدم فعلًا على إصدار كبير ينتظر.",
    about_expertise: "أطوّر تطبيقات موبايل متعددة المنصات باستخدام Flutter وDart، وأربطها بالخدمات السحابية وواجهات API، وأصمّم هياكل البيانات والصلاحيات التي تعتمد عليها أنظمة الأعمال.",
    about_business: "يُتفق على كل مشروع كتابيًا قبل بدء التطوير: ما الذي سيُبنى، وعلى أي مراحل، وماذا تُسلّم كل مرحلة. ترى برنامجًا يعمل طوال فترة التنفيذ، وتُرتَّب الصيانة ضمن الاتفاق.",
    process: [
      { title: "الفهم", text: "نرسم سير العمل كما هو اليوم، ونتفق على المشكلة الأولى بالحل." },
      { title: "التحديد", text: "يُكتب نطاق العمل والمراحل والمسؤوليات ويُوقَّع عليها قبل كتابة أي كود." },
      { title: "التصميم", text: "تراجع الشاشات والمسارات الرئيسية بينما لا يزال التعديل سريعًا." },
      { title: "البناء", text: "يسير التطوير على مراحل قصيرة، تنتهي كل منها بنسخة يمكنك تجربتها." },
      { title: "الإطلاق والدعم", text: "الإصدار والتسليم لفريقك، ثم الصيانة وفق الشروط المتفق عليها." },
    ],
    highlights: ["تواصل مباشر مع المطوّر", "واجهات بالعربية والإنجليزية", "نطاق مكتوب وعقد مهني"],
    availability_note: "",
    seo_title: "ESLAM HESSEN | مطوّر تطبيقات موبايل وبرمجيات أعمال",
    seo_description: "مطوّر مستقل يبني تطبيقات موبايل مخصصة وأنظمة لإدارة الأعمال للشركات في مصر والسعودية والإمارات وحول العالم.",
    footer_text: "برمجيات مخصصة للشركات، تُطوَّر بعقود مهنية.",
    maintenance_message: "يجري تحديث الموقع وسيعود قريبًا.",
  },
};

export const categories = [
  {
    slug: "business-management",
    icon: "briefcase-business",
    translations: {
      en: {
        name: "Business Management Software",
        description: "Systems that support daily operations and decisions.",
      },
      ar: { name: "برمجيات إدارة الأعمال", description: "أنظمة تدعم التشغيل اليومي واتخاذ القرار." },
    },
  },
  {
    slug: "industrial-erp",
    icon: "factory",
    translations: {
      en: { name: "Industrial ERP", description: "Production, inventory and accounts for industrial companies." },
      ar: { name: "أنظمة ERP صناعية", description: "الإنتاج والمخزون والحسابات للشركات الصناعية." },
    },
  },
  {
    slug: "marketplace",
    icon: "store",
    translations: {
      en: { name: "Marketplace", description: "Platforms that connect buyers with suppliers." },
      ar: { name: "منصات السوق", description: "منصات تربط المشترين بالموردين." },
    },
  },
  {
    slug: "ai-accessibility",
    icon: "accessibility",
    translations: {
      en: {
        name: "AI & Accessibility",
        description: "Assistive applications that make technology easier to reach.",
      },
      ar: { name: "الذكاء الاصطناعي وسهولة الوصول", description: "تطبيقات مساعدة تجعل التقنية أقرب للجميع." },
    },
  },
];

export const projects = [
  {
    slug: "aerqon",
    category: "business-management",
    status: "in_development",
    technologies: ["Flutter", "Dart", "REST APIs", "Firebase"],
    translations: {
      en: {
        title: "AERQON",
        short_description: "A business operations and management application.",
        body: "A business operations and management application designed to support operational workflows and decision-making.",
      },
      ar: {
        title: "AERQON",
        short_description: "تطبيق لإدارة الأعمال والعمليات.",
        body: "تطبيق لإدارة الأعمال والعمليات، صُمّم لدعم سير العمل التشغيلي واتخاذ القرار.",
      },
    },
  },
  {
    slug: "mixora",
    category: "industrial-erp",
    status: "concept",
    technologies: [],
    translations: {
      en: {
        title: "MIXORA",
        short_description: "A management system concept for ready-mix concrete plants.",
        body: "A management system concept for ready-mix concrete plants, covering production, inventory, operations, accounts, and reporting.",
      },
      ar: {
        title: "MIXORA",
        short_description: "تصوّر لنظام إدارة محطات الخرسانة الجاهزة.",
        body: "تصوّر لنظام إدارة محطات الخرسانة الجاهزة، يغطي الإنتاج والمخزون والعمليات والحسابات والتقارير.",
      },
    },
  },
  {
    slug: "noloop",
    category: "marketplace",
    status: "concept",
    technologies: [],
    translations: {
      en: {
        title: "NOLOOP",
        short_description: "A dental supplies marketplace concept for clinics and suppliers.",
        body: "A dental supplies marketplace concept connecting dental clinics with suppliers through quotation and purchasing workflows.",
      },
      ar: {
        title: "NOLOOP",
        short_description: "تصوّر لسوق مستلزمات طب الأسنان يجمع العيادات والموردين.",
        body: "تصوّر لسوق مستلزمات طب الأسنان، يربط العيادات بالموردين عبر مسارات عروض الأسعار والشراء.",
      },
    },
  },
  {
    slug: "qudra",
    category: "ai-accessibility",
    status: "concept",
    technologies: [],
    translations: {
      en: {
        title: "QUDRA",
        short_description: "A mobile application project for visually impaired users.",
        body: "A mobile application project designed to support visually impaired users through camera-based recognition and voice assistance.",
      },
      ar: {
        title: "QUDRA",
        short_description: "مشروع تطبيق موبايل لذوي الإعاقة البصرية.",
        body: "مشروع تطبيق موبايل صُمّم لدعم ذوي الإعاقة البصرية من خلال التعرّف بالكاميرا والمساعدة الصوتية.",
      },
    },
  },
];

export const services = [
  {
    slug: "mobile-application-development",
    icon: "smartphone",
    translations: {
      en: {
        title: "Mobile Application Development",
        description: "Applications for iPhone and Android, planned around what your customers or staff need to get done.",
        features: ["Product scope and screen design", "iPhone and Android versions", "Store submission support"],
        target_clients: "Companies launching a customer or staff application",
      },
      ar: {
        title: "تطوير تطبيقات الموبايل",
        description: "تطبيقات لأجهزة iPhone وAndroid، تُخطَّط حول ما يحتاج عملاؤك أو موظفوك إلى إنجازه.",
        features: ["تحديد نطاق المنتج وتصميم الشاشات", "نسختان لأجهزة iPhone وAndroid", "المساعدة في النشر على المتاجر"],
        target_clients: "الشركات التي تطلق تطبيقًا لعملائها أو موظفيها",
      },
    },
  },
  {
    slug: "flutter-development",
    icon: "layers",
    translations: {
      en: {
        title: "Flutter Development",
        description: "One Flutter codebase for several platforms, so features reach every user at the same time.",
        features: [
          "New Flutter applications",
          "Improvements to existing Flutter code",
          "Arabic and right-to-left interfaces",
        ],
        target_clients: "Teams that want one codebase instead of two",
      },
      ar: {
        title: "تطوير Flutter",
        description: "قاعدة كود واحدة بتقنية Flutter لعدة منصات، فتصل المزايا إلى كل المستخدمين في الوقت نفسه.",
        features: ["تطبيقات Flutter جديدة", "تحسين كود Flutter قائم", "واجهات عربية من اليمين إلى اليسار"],
        target_clients: "الفرق التي تريد قاعدة كود واحدة بدل اثنتين",
      },
    },
  },
  {
    slug: "business-management-systems",
    icon: "briefcase-business",
    translations: {
      en: {
        title: "Custom Business Management Systems",
        description: "Replace scattered spreadsheets and paper with one system shaped to the way your company works.",
        features: ["Workflows and approvals", "Roles and permissions", "Reports for managers"],
        target_clients: "Growing companies that run on spreadsheets",
      },
      ar: {
        title: "أنظمة إدارة أعمال مخصصة",
        description: "استبدل الجداول المتفرقة والأوراق بنظام واحد يناسب طريقة عمل شركتك.",
        features: ["مسارات عمل وموافقات", "أدوار وصلاحيات", "تقارير للمديرين"],
        target_clients: "الشركات النامية التي تعتمد على جداول البيانات",
      },
    },
  },
  {
    slug: "erp-operations-management",
    icon: "factory",
    translations: {
      en: {
        title: "ERP & Operations Management Solutions",
        description: "Production, inventory, purchasing and accounts connected, so one entry updates everything that depends on it.",
        features: [
          "Inventory and production tracking",
          "Purchasing and supplier records",
          "Operational and financial reports",
        ],
        target_clients: "Factories, plants and distribution companies",
      },
      ar: {
        title: "حلول ERP وإدارة العمليات",
        description: "ربط الإنتاج والمخزون والمشتريات والحسابات، بحيث يحدّث الإدخال الواحد كل ما يعتمد عليه.",
        features: ["متابعة المخزون والإنتاج", "المشتريات وسجلات الموردين", "تقارير تشغيلية ومالية"],
        target_clients: "المصانع والمحطات وشركات التوزيع",
      },
    },
  },
  {
    slug: "api-integration",
    icon: "plug",
    translations: {
      en: {
        title: "API Integration",
        description: "Connect your application to payment, messaging, accounting or internal systems through their APIs.",
        features: [
          "Integration with third-party services",
          "Data exchange between systems",
          "Error handling and monitoring",
        ],
        target_clients: "Companies whose systems do not talk to each other",
      },
      ar: {
        title: "ربط واجهات API",
        description: "ربط تطبيقك بأنظمة الدفع أو الرسائل أو المحاسبة أو الأنظمة الداخلية عبر واجهات API.",
        features: ["الربط بخدمات خارجية", "تبادل البيانات بين الأنظمة", "معالجة الأخطاء والمتابعة"],
        target_clients: "الشركات التي لا تتواصل أنظمتها فيما بينها",
      },
    },
  },
  {
    slug: "firebase-development",
    icon: "flame",
    translations: {
      en: {
        title: "Firebase Development",
        description: "Sign-in, real-time data, file storage and server functions on Firebase, with access rules that protect your data.",
        features: ["Authentication and user roles", "Firestore data design", "Security rules"],
        target_clients: "Products that need a cloud backend quickly",
      },
      ar: {
        title: "تطوير Firebase",
        description: "تسجيل الدخول والبيانات الفورية وتخزين الملفات ووظائف الخادم على Firebase، مع قواعد وصول تحمي بياناتك.",
        features: ["المصادقة وأدوار المستخدمين", "تصميم بيانات Firestore", "قواعد الأمان"],
        target_clients: "المنتجات التي تحتاج إلى خلفية سحابية بسرعة",
      },
    },
  },
  {
    slug: "maintenance-support",
    icon: "wrench",
    translations: {
      en: {
        title: "Software Maintenance & Support",
        description: "Keep existing software dependable: fixes, updates and gradual improvements under an agreed plan.",
        features: ["Bug fixing", "Platform and dependency updates", "Planned improvements"],
        target_clients: "Companies with software already in use",
      },
      ar: {
        title: "صيانة البرمجيات ودعمها",
        description: "حافظ على اعتمادية برنامجك الحالي: إصلاحات وتحديثات وتحسينات تدريجية ضمن خطة متفق عليها.",
        features: ["إصلاح الأخطاء", "تحديث المنصات والمكتبات", "تحسينات مخططة"],
        target_clients: "الشركات التي لديها برامج قيد الاستخدام",
      },
    },
  },
  {
    slug: "custom-software-solutions",
    icon: "puzzle",
    translations: {
      en: {
        title: "Custom Software Solutions",
        description: "When no ready-made product fits, we define the problem together and build the tool it needs.",
        features: ["Requirements analysis", "Prototype before full build", "Documentation and handover"],
        target_clients: "Companies with a process that is unlike any other",
      },
      ar: {
        title: "حلول برمجية مخصصة",
        description: "حين لا يناسبك منتج جاهز، نحدّد المشكلة معًا ونبني الأداة التي تحتاجها.",
        features: ["تحليل المتطلبات", "نموذج أولي قبل البناء الكامل", "التوثيق والتسليم"],
        target_clients: "الشركات ذات سير العمل المختلف عن غيرها",
      },
    },
  },
];

export const skills = [
  { name: "Flutter", name_ar: "", icon: "layers", category: "mobile" },
  { name: "Dart", name_ar: "", icon: "code", category: "mobile" },
  { name: "Firebase Authentication", name_ar: "", icon: "lock", category: "backend" },
  { name: "Cloud Firestore", name_ar: "", icon: "database", category: "backend" },
  { name: "Cloud Functions", name_ar: "", icon: "cloud", category: "backend" },
  { name: "REST APIs", name_ar: "", icon: "plug", category: "apis" },
  { name: "JSON", name_ar: "", icon: "braces", category: "apis" },
  { name: "Git", name_ar: "", icon: "git-branch", category: "tools" },
  { name: "GitHub", name_ar: "", icon: "folder-git", category: "tools" },
  { name: "Responsive interfaces", name_ar: "واجهات متجاوبة", icon: "smartphone", category: "design" },
  { name: "Arabic and RTL interfaces", name_ar: "واجهات عربية RTL", icon: "languages", category: "design" },
];

// ---- The same content in the shape of the database documents (src/types/content.ts).
const projectText = ({ title, short_description, body }) => ({
  title, short_description, content: [{ type: "paragraph", text: body }], problem: "", solution: "", features: [],
  responsibilities: [], process: [], challenges: [], duration: "", seo_title: "", seo_description: "",
});
export const projectDoc = ({ slug, status, technologies, translations }, category_id) => ({
  slug, status, technologies, category_id, publication: "draft", published_at: null, is_featured: false, client_name: "",
  live_url: "", google_play_url: "", app_store_url: "", github_url: "", images: [],
  translations: { en: projectText(translations.en), ar: projectText(translations.ar) },
});
export const categoryDoc = (c) => ({ ...c, is_active: true });
export const serviceDoc = (s) => ({
  ...s, is_active: true,
  translations: { en: { ...s.translations.en, cta_label: "" }, ar: { ...s.translations.ar, cta_label: "" } },
});
export const skillDoc = (s) => ({ ...s, logo_id: null, is_visible: true });
export const settingsDoc = {
  content: siteText, contact_email: contact.email, whatsapp_number: contact.whatsapp,
  links: contact.linkedin ? { linkedin: { url: contact.linkedin, is_visible: true } } : {},
};
