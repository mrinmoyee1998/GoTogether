"use client";

import { useActionState } from "react";
import { Loader2, PlayCircle } from "lucide-react";
import { signInAsDemo } from "@/lib/actions/auth";
import { Button, type ButtonProps } from "@/components/ui/button";
import { DEMO_ACCOUNT } from "@/lib/constants";
import { cn } from "@/lib/utils";

/** Signs in to the shared demo account in one click. */
export function DemoLoginButton({
  next, label = "Try the demo — no sign-up", className, ...props
}: ButtonProps & { next?: string; label?: string }) {
  const [state, action, pending] = useActionState(signInAsDemo, null);
  return (
    <form action={action} className={cn("contents")}>
      <input type="hidden" name="next" value={next ?? ""} />
      <Button type="submit" disabled={pending} aria-busy={pending} className={className} {...props}>
        {pending ? <Loader2 className="animate-spin" /> : <PlayCircle />} {pending ? "Opening the demo…" : label}
      </Button>
      {state && !state.ok && <p role="alert" className="text-sm font-semibold text-destructive">{state.error}</p>}
    </form>
  );
}

/** Demo credentials box for the login page, so people can also type them in. */
export function DemoLoginCard({ next }: { next?: string }) {
  return (
    <div className="space-y-3 rounded-2xl border border-dashed border-primary/40 bg-accent/60 p-4">
      <div>
        <p className="text-sm font-bold">Just looking around?</p>
        <p className="mt-0.5 text-sm text-muted-foreground">
          Use the shared demo account. It already has a plan with requests to approve.
        </p>
        <dl className="mt-2 grid grid-cols-[auto_1fr] gap-x-3 gap-y-0.5 text-sm">
          <dt className="text-muted-foreground">Email</dt>
          <dd className="font-mono font-semibold select-all">{DEMO_ACCOUNT.email}</dd>
          <dt className="text-muted-foreground">Password</dt>
          <dd className="font-mono font-semibold select-all">{DEMO_ACCOUNT.password}</dd>
        </dl>
      </div>
      <DemoLoginButton next={next} variant="outline" className="w-full" label="Log in as the demo user" />
    </div>
  );
}
