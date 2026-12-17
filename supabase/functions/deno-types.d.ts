// Ambient TypeScript declarations for Supabase Edge Functions (Deno runtime)
// so IDE TypeScript diagnostics resolve Deno globals and URL imports cleanly.

declare namespace Deno {
  export const env: {
    get(key: string): string | undefined;
  };
}

declare module "https://deno.land/std@0.168.0/http/server.ts" {
  export function serve(
    handler: (req: Request) => Response | Promise<Response>,
  ): void;
}

declare module "https://esm.sh/@supabase/supabase-js@2" {
  export interface SupabaseClient {
    auth: {
      getUser(): Promise<{
        data: { user: { id: string; email?: string } | null };
        error: unknown;
      }>;
    };
    rpc(
      fn: string,
      args?: Record<string, unknown>,
    ): Promise<{
      data: unknown;
      error: { message?: string } | null;
    }>;
    from(table: string): {
      select(columns?: string): {
        eq(column: string, value: unknown): {
          maybeSingle(): Promise<{
            data: Record<string, unknown> | null;
            error: { message?: string } | null;
          }>;
        };
      };
      update(values: Record<string, unknown>): {
        eq(
          column: string,
          value: unknown,
        ): Promise<{ error: { message?: string } | null }> & {
          select(columns?: string): {
            maybeSingle(): Promise<{
              data: Record<string, unknown> | null;
              error: { message?: string } | null;
            }>;
          };
        };
      };
    };
  }

  export function createClient(
    supabaseUrl: string,
    supabaseKey: string,
    options?: Record<string, unknown>,
  ): SupabaseClient;
}
