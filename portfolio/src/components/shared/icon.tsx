import {
  Accessibility, Bell, Blocks, Bot, Braces, BriefcaseBusiness, Building2, Camera, ChartColumn, Cloud, Code, Cog, CreditCard,
  Database, Factory, FileText, Flame, Folder, FolderGit, GitBranch, Globe, Handshake, HeartPulse, Languages, Layers, Lock,
  MapPin, MessageSquare, Mic, Monitor, Package, Palette, PenTool, Plug, Puzzle, Rocket, Server, ShieldCheck, ShoppingCart,
  Smartphone, Sparkles, Store, Terminal, Truck, Users, Warehouse, Workflow, Wrench, type LucideIcon,
} from "lucide-react";

/** The icons an administrator can choose from. The keys are stored in the database. */
export const icons: Record<string, LucideIcon> = {
  accessibility: Accessibility, bell: Bell, blocks: Blocks, bot: Bot, braces: Braces, "briefcase-business": BriefcaseBusiness,
  building: Building2, camera: Camera, chart: ChartColumn, cloud: Cloud, code: Code, cog: Cog, "credit-card": CreditCard,
  database: Database, factory: Factory, "file-text": FileText, flame: Flame, folder: Folder, "folder-git": FolderGit,
  "git-branch": GitBranch, globe: Globe, handshake: Handshake, "heart-pulse": HeartPulse, languages: Languages, layers: Layers,
  lock: Lock, "map-pin": MapPin, message: MessageSquare, mic: Mic, monitor: Monitor, package: Package, palette: Palette,
  "pen-tool": PenTool, plug: Plug, puzzle: Puzzle, rocket: Rocket, server: Server, "shield-check": ShieldCheck,
  "shopping-cart": ShoppingCart, smartphone: Smartphone, sparkles: Sparkles, store: Store, terminal: Terminal, truck: Truck,
  users: Users, warehouse: Warehouse, workflow: Workflow, wrench: Wrench,
};

export function Icon({ name, className }: { name: string; className?: string }) {
  const Glyph = icons[name] ?? Code;
  return <Glyph aria-hidden className={className} />;
}
