
export type Json = string | number | boolean | null | { [key: string]: Json | undefined } | Json[]

export type Database = {
  
  "public": {
          Tables: {
            "categories": {
                  Row: {
                    "created_at": string,"icon": string,"id": string,"is_active": boolean,"slug": string,"sort_order": number,"updated_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "created_at"?: string,"icon"?: string,"id"?: string,"is_active"?: boolean,"slug": string,"sort_order"?: number,"updated_at"?: string
                  }
                  Update: {
                    "created_at"?: string,"icon"?: string,"id"?: string,"is_active"?: boolean,"slug"?: string,"sort_order"?: number,"updated_at"?: string
                  }
                  Relationships: [
                    
                  ]
                },"category_translations": {
                  Row: {
                    "category_id": string,"description": string,"locale": Database["public"]['Enums']["locale_code"],"name": string,"updated_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "category_id": string,"description"?: string,"locale": Database["public"]['Enums']["locale_code"],"name": string,"updated_at"?: string
                  }
                  Update: {
                    "category_id"?: string,"description"?: string,"locale"?: Database["public"]['Enums']["locale_code"],"name"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "category_translations_category_id_fkey"
      columns: ["category_id"]
isOneToOne: false
      referencedRelation: "categories"
      referencedColumns: ["id"]
    }
                  ]
                },"inquiries": {
                  Row: {
                    "budget": string,"company": string,"country": string,"created_at": string,"email": string,"id": string,"is_read": boolean,"locale": Database["public"]['Enums']["locale_code"],"message": string,"name": string,"phone": string,"project_type": string,"status": Database["public"]['Enums']["inquiry_status"],"updated_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "budget": string,"company"?: string,"country": string,"created_at"?: string,"email": string,"id"?: string,"is_read"?: boolean,"locale": Database["public"]['Enums']["locale_code"],"message": string,"name": string,"phone"?: string,"project_type": string,"status"?: Database["public"]['Enums']["inquiry_status"],"updated_at"?: string
                  }
                  Update: {
                    "budget"?: string,"company"?: string,"country"?: string,"created_at"?: string,"email"?: string,"id"?: string,"is_read"?: boolean,"locale"?: Database["public"]['Enums']["locale_code"],"message"?: string,"name"?: string,"phone"?: string,"project_type"?: string,"status"?: Database["public"]['Enums']["inquiry_status"],"updated_at"?: string
                  }
                  Relationships: [
                    
                  ]
                },"inquiry_notes": {
                  Row: {
                    "author_id": string | null,"body": string,"created_at": string,"id": string,"inquiry_id": string,"updated_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "author_id"?: string | null,"body": string,"created_at"?: string,"id"?: string,"inquiry_id": string,"updated_at"?: string
                  }
                  Update: {
                    "author_id"?: string | null,"body"?: string,"created_at"?: string,"id"?: string,"inquiry_id"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "inquiry_notes_inquiry_id_fkey"
      columns: ["inquiry_id"]
isOneToOne: false
      referencedRelation: "inquiries"
      referencedColumns: ["id"]
    }
                  ]
                },"media_library": {
                  Row: {
                    "bucket": string,"created_at": string,"file_name": string,"folder": string,"height": number | null,"id": string,"mime_type": string,"path": string,"size_bytes": number,"updated_at": string,"uploaded_by": string | null,"width": number | null
                  }
                  ComputedFields: never
                  Insert: {
                    "bucket": string,"created_at"?: string,"file_name": string,"folder"?: string,"height"?: number | null,"id"?: string,"mime_type": string,"path": string,"size_bytes": number,"updated_at"?: string,"uploaded_by"?: string | null,"width"?: number | null
                  }
                  Update: {
                    "bucket"?: string,"created_at"?: string,"file_name"?: string,"folder"?: string,"height"?: number | null,"id"?: string,"mime_type"?: string,"path"?: string,"size_bytes"?: number,"updated_at"?: string,"uploaded_by"?: string | null,"width"?: number | null
                  }
                  Relationships: [
                    
                  ]
                },"profiles": {
                  Row: {
                    "created_at": string,"full_name": string,"id": string,"updated_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "created_at"?: string,"full_name"?: string,"id": string,"updated_at"?: string
                  }
                  Update: {
                    "created_at"?: string,"full_name"?: string,"id"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    
                  ]
                },"project_images": {
                  Row: {
                    "alt_ar": string,"alt_en": string,"created_at": string,"id": string,"is_cover": boolean,"media_id": string,"project_id": string,"sort_order": number,"updated_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "alt_ar"?: string,"alt_en"?: string,"created_at"?: string,"id"?: string,"is_cover"?: boolean,"media_id": string,"project_id": string,"sort_order"?: number,"updated_at"?: string
                  }
                  Update: {
                    "alt_ar"?: string,"alt_en"?: string,"created_at"?: string,"id"?: string,"is_cover"?: boolean,"media_id"?: string,"project_id"?: string,"sort_order"?: number,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "project_images_media_id_fkey"
      columns: ["media_id"]
isOneToOne: false
      referencedRelation: "media_library"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "project_images_project_id_fkey"
      columns: ["project_id"]
isOneToOne: false
      referencedRelation: "projects"
      referencedColumns: ["id"]
    }
                  ]
                },"project_translations": {
                  Row: {
                    "challenges": NonNullable<Json>,"content": NonNullable<Json>,"duration": string,"features": (string)[],"locale": Database["public"]['Enums']["locale_code"],"problem": string,"process": (string)[],"project_id": string,"responsibilities": (string)[],"seo_description": string,"seo_title": string,"short_description": string,"solution": string,"title": string,"updated_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "challenges"?: NonNullable<Json>,"content"?: NonNullable<Json>,"duration"?: string,"features"?: (string)[],"locale": Database["public"]['Enums']["locale_code"],"problem"?: string,"process"?: (string)[],"project_id": string,"responsibilities"?: (string)[],"seo_description"?: string,"seo_title"?: string,"short_description"?: string,"solution"?: string,"title"?: string,"updated_at"?: string
                  }
                  Update: {
                    "challenges"?: NonNullable<Json>,"content"?: NonNullable<Json>,"duration"?: string,"features"?: (string)[],"locale"?: Database["public"]['Enums']["locale_code"],"problem"?: string,"process"?: (string)[],"project_id"?: string,"responsibilities"?: (string)[],"seo_description"?: string,"seo_title"?: string,"short_description"?: string,"solution"?: string,"title"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "project_translations_project_id_fkey"
      columns: ["project_id"]
isOneToOne: false
      referencedRelation: "projects"
      referencedColumns: ["id"]
    }
                  ]
                },"projects": {
                  Row: {
                    "app_store_url": string | null,"category_id": string | null,"client_name": string | null,"created_at": string,"github_url": string | null,"google_play_url": string | null,"id": string,"is_featured": boolean,"live_url": string | null,"publication": Database["public"]['Enums']["publication_status"],"published_at": string | null,"slug": string,"sort_order": number,"status": Database["public"]['Enums']["project_status"],"technologies": (string)[],"updated_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "app_store_url"?: string | null,"category_id"?: string | null,"client_name"?: string | null,"created_at"?: string,"github_url"?: string | null,"google_play_url"?: string | null,"id"?: string,"is_featured"?: boolean,"live_url"?: string | null,"publication"?: Database["public"]['Enums']["publication_status"],"published_at"?: string | null,"slug": string,"sort_order"?: number,"status"?: Database["public"]['Enums']["project_status"],"technologies"?: (string)[],"updated_at"?: string
                  }
                  Update: {
                    "app_store_url"?: string | null,"category_id"?: string | null,"client_name"?: string | null,"created_at"?: string,"github_url"?: string | null,"google_play_url"?: string | null,"id"?: string,"is_featured"?: boolean,"live_url"?: string | null,"publication"?: Database["public"]['Enums']["publication_status"],"published_at"?: string | null,"slug"?: string,"sort_order"?: number,"status"?: Database["public"]['Enums']["project_status"],"technologies"?: (string)[],"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "projects_category_id_fkey"
      columns: ["category_id"]
isOneToOne: false
      referencedRelation: "categories"
      referencedColumns: ["id"]
    }
                  ]
                },"service_translations": {
                  Row: {
                    "cta_label": string,"description": string,"features": (string)[],"locale": Database["public"]['Enums']["locale_code"],"service_id": string,"target_clients": string,"title": string,"updated_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "cta_label"?: string,"description"?: string,"features"?: (string)[],"locale": Database["public"]['Enums']["locale_code"],"service_id": string,"target_clients"?: string,"title": string,"updated_at"?: string
                  }
                  Update: {
                    "cta_label"?: string,"description"?: string,"features"?: (string)[],"locale"?: Database["public"]['Enums']["locale_code"],"service_id"?: string,"target_clients"?: string,"title"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "service_translations_service_id_fkey"
      columns: ["service_id"]
isOneToOne: false
      referencedRelation: "services"
      referencedColumns: ["id"]
    }
                  ]
                },"services": {
                  Row: {
                    "created_at": string,"icon": string,"id": string,"is_active": boolean,"slug": string,"sort_order": number,"updated_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "created_at"?: string,"icon"?: string,"id"?: string,"is_active"?: boolean,"slug": string,"sort_order"?: number,"updated_at"?: string
                  }
                  Update: {
                    "created_at"?: string,"icon"?: string,"id"?: string,"is_active"?: boolean,"slug"?: string,"sort_order"?: number,"updated_at"?: string
                  }
                  Relationships: [
                    
                  ]
                },"site_settings": {
                  Row: {
                    "accent_color": string,"availability": Database["public"]['Enums']["availability"],"contact_email": string,"contact_form_enabled": boolean,"content": NonNullable<Json>,"created_at": string,"cv_ar_id": string | null,"cv_en_id": string | null,"default_locale": Database["public"]['Enums']["locale_code"],"enabled_locales": (Database["public"]['Enums']["locale_code"])[],"favicon_id": string | null,"ga_id": string,"id": boolean,"logo_id": string | null,"maintenance_mode": boolean,"og_image_id": string | null,"primary_color": string,"profile_image_id": string | null,"secondary_color": string,"updated_at": string,"whatsapp_number": string
                  }
                  ComputedFields: never
                  Insert: {
                    "accent_color"?: string,"availability"?: Database["public"]['Enums']["availability"],"contact_email"?: string,"contact_form_enabled"?: boolean,"content"?: NonNullable<Json>,"created_at"?: string,"cv_ar_id"?: string | null,"cv_en_id"?: string | null,"default_locale"?: Database["public"]['Enums']["locale_code"],"enabled_locales"?: (Database["public"]['Enums']["locale_code"])[],"favicon_id"?: string | null,"ga_id"?: string,"id"?: boolean,"logo_id"?: string | null,"maintenance_mode"?: boolean,"og_image_id"?: string | null,"primary_color"?: string,"profile_image_id"?: string | null,"secondary_color"?: string,"updated_at"?: string,"whatsapp_number"?: string
                  }
                  Update: {
                    "accent_color"?: string,"availability"?: Database["public"]['Enums']["availability"],"contact_email"?: string,"contact_form_enabled"?: boolean,"content"?: NonNullable<Json>,"created_at"?: string,"cv_ar_id"?: string | null,"cv_en_id"?: string | null,"default_locale"?: Database["public"]['Enums']["locale_code"],"enabled_locales"?: (Database["public"]['Enums']["locale_code"])[],"favicon_id"?: string | null,"ga_id"?: string,"id"?: boolean,"logo_id"?: string | null,"maintenance_mode"?: boolean,"og_image_id"?: string | null,"primary_color"?: string,"profile_image_id"?: string | null,"secondary_color"?: string,"updated_at"?: string,"whatsapp_number"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "site_settings_cv_ar_id_fkey"
      columns: ["cv_ar_id"]
isOneToOne: false
      referencedRelation: "media_library"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "site_settings_cv_en_id_fkey"
      columns: ["cv_en_id"]
isOneToOne: false
      referencedRelation: "media_library"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "site_settings_favicon_id_fkey"
      columns: ["favicon_id"]
isOneToOne: false
      referencedRelation: "media_library"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "site_settings_logo_id_fkey"
      columns: ["logo_id"]
isOneToOne: false
      referencedRelation: "media_library"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "site_settings_og_image_id_fkey"
      columns: ["og_image_id"]
isOneToOne: false
      referencedRelation: "media_library"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "site_settings_profile_image_id_fkey"
      columns: ["profile_image_id"]
isOneToOne: false
      referencedRelation: "media_library"
      referencedColumns: ["id"]
    }
                  ]
                },"skills": {
                  Row: {
                    "category": Database["public"]['Enums']["skill_category"],"created_at": string,"icon": string,"id": string,"is_visible": boolean,"logo_id": string | null,"name": string,"name_ar": string,"sort_order": number,"updated_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "category": Database["public"]['Enums']["skill_category"],"created_at"?: string,"icon"?: string,"id"?: string,"is_visible"?: boolean,"logo_id"?: string | null,"name": string,"name_ar"?: string,"sort_order"?: number,"updated_at"?: string
                  }
                  Update: {
                    "category"?: Database["public"]['Enums']["skill_category"],"created_at"?: string,"icon"?: string,"id"?: string,"is_visible"?: boolean,"logo_id"?: string | null,"name"?: string,"name_ar"?: string,"sort_order"?: number,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "skills_logo_id_fkey"
      columns: ["logo_id"]
isOneToOne: false
      referencedRelation: "media_library"
      referencedColumns: ["id"]
    }
                  ]
                },"social_links": {
                  Row: {
                    "created_at": string,"id": string,"is_visible": boolean,"platform": string,"sort_order": number,"updated_at": string,"url": string
                  }
                  ComputedFields: never
                  Insert: {
                    "created_at"?: string,"id"?: string,"is_visible"?: boolean,"platform": string,"sort_order"?: number,"updated_at"?: string,"url"?: string
                  }
                  Update: {
                    "created_at"?: string,"id"?: string,"is_visible"?: boolean,"platform"?: string,"sort_order"?: number,"updated_at"?: string,"url"?: string
                  }
                  Relationships: [
                    
                  ]
                },"testimonial_translations": {
                  Row: {
                    "client_name": string,"company": string,"content": string,"locale": Database["public"]['Enums']["locale_code"],"position": string,"testimonial_id": string,"updated_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "client_name": string,"company"?: string,"content": string,"locale": Database["public"]['Enums']["locale_code"],"position"?: string,"testimonial_id": string,"updated_at"?: string
                  }
                  Update: {
                    "client_name"?: string,"company"?: string,"content"?: string,"locale"?: Database["public"]['Enums']["locale_code"],"position"?: string,"testimonial_id"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "testimonial_translations_testimonial_id_fkey"
      columns: ["testimonial_id"]
isOneToOne: false
      referencedRelation: "testimonials"
      referencedColumns: ["id"]
    }
                  ]
                },"testimonials": {
                  Row: {
                    "created_at": string,"id": string,"image_id": string | null,"is_featured": boolean,"is_visible": boolean,"sort_order": number,"updated_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "created_at"?: string,"id"?: string,"image_id"?: string | null,"is_featured"?: boolean,"is_visible"?: boolean,"sort_order"?: number,"updated_at"?: string
                  }
                  Update: {
                    "created_at"?: string,"id"?: string,"image_id"?: string | null,"is_featured"?: boolean,"is_visible"?: boolean,"sort_order"?: number,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "testimonials_image_id_fkey"
      columns: ["image_id"]
isOneToOne: false
      referencedRelation: "media_library"
      referencedColumns: ["id"]
    }
                  ]
                }
          }
          Views: {
            [_ in never]: never
          }
          Functions: {
            "dashboard_stats":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"delete_category":
{ Args: { "reassign_to"?: string,"target": string }; Returns: undefined
                           },
"duplicate_project":
{ Args: { "source": string }; Returns: string
                           },
"hit_rate_limit":
{ Args: { "p_bucket": string,"p_key": string,"p_max": number,"p_window_seconds": number }; Returns: boolean
                           },
"is_admin":
{ Args: Record<PropertyKey, never>; Returns: boolean
                           },
"media_in_use":
{ Args: { "ids": (string)[] }; Returns: string[]
                           },
"reorder_items":
{ Args: { "ids": (string)[],"target": string }; Returns: undefined
                           },
"save_category":
{ Args: { "p": Json }; Returns: string
                           },
"save_project":
{ Args: { "p": Json }; Returns: string
                           },
"save_service":
{ Args: { "p": Json }; Returns: string
                           },
"save_testimonial":
{ Args: { "p": Json }; Returns: string
                           },
"set_owner":
{ Args: { "owner_email": string }; Returns: string
                           }
          }
          Enums: {
            "availability": "available"|"limited"|"unavailable","inquiry_status": "new"|"contacted"|"meeting_scheduled"|"proposal_sent"|"negotiation"|"won"|"lost","locale_code": "en"|"ar","project_status": "concept"|"in_development"|"completed"|"live"|"on_hold","publication_status": "draft"|"published"|"archived","skill_category": "mobile"|"backend"|"apis"|"tools"|"design"
          }
          CompositeTypes: {
            [_ in never]: never
          }
        }
}

type DatabaseWithoutInternals = Omit<Database, '__InternalSupabase'>

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never = never
> = DefaultSchemaTableNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
  ? (DefaultSchema["Tables"] & DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
      Row: infer R
    }
    ? R
    : never
  : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never = never
> = DefaultSchemaTableNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
  ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
      Insert: infer I
    }
    ? I
    : never
  : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never = never
> = DefaultSchemaTableNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
  ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
      Update: infer U
    }
    ? U
    : never
  : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never = never
> = DefaultSchemaEnumNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
  ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
  : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never = never
> = PublicCompositeTypeNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
  ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
  : never

export const Constants = {
  "public": {
          Enums: {
            "availability": ["available", "limited", "unavailable"],"inquiry_status": ["new", "contacted", "meeting_scheduled", "proposal_sent", "negotiation", "won", "lost"],"locale_code": ["en", "ar"],"project_status": ["concept", "in_development", "completed", "live", "on_hold"],"publication_status": ["draft", "published", "archived"],"skill_category": ["mobile", "backend", "apis", "tools", "design"]
          }
        }
} as const
