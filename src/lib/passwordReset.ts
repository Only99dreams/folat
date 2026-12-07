/**
 * Password Reset Service
 * Handles password reset flows with Resend email integration
 */

import { supabase } from "./supabase";

/**
 * Initiate password reset for user
 * Uses edge function to generate reset link and send via Resend
 */
export async function initiatePasswordReset(email: string): Promise<{
  success: boolean;
  error?: string;
}> {
  try {
    const { error } = await supabase.functions.invoke("reset-password", {
      body: {
        email,
        redirectTo: `${window.location.origin}/reset-password`,
      },
    });

    if (error) {
      console.error("Password reset error:", error);

      // supabase-js only says "Edge Function returned a non-2xx status code".
      // The real message is in the response body attached to error.context.
      let detail = error.message || "Failed to initiate password reset";
      const context = (error as { context?: Response }).context;
      if (context) {
        try {
          const body = (await context.json()) as { error?: string; message?: string };
          detail = body.error || body.message || JSON.stringify(body);
        } catch {
          detail = `${context.status} ${context.statusText}`.trim() || detail;
        }
      }

      return { success: false, error: detail };
    }

    return { success: true };
  } catch (err) {
    console.error("Password reset error:", err);
    return {
      success: false,
      error: err instanceof Error ? err.message : "Password reset failed",
    };
  }
}

/**
 * Update password after reset
 */
export async function updatePassword(newPassword: string): Promise<{
  success: boolean;
  error?: string;
}> {
  try {
    const { error } = await supabase.auth.updateUser({
      password: newPassword,
    });

    if (error) {
      return {
        success: false,
        error: error.message || "Failed to update password",
      };
    }

    return { success: true };
  } catch (err) {
    console.error("Update password error:", err);
    return {
      success: false,
      error: err instanceof Error ? err.message : "Password update failed",
    };
  }
}
