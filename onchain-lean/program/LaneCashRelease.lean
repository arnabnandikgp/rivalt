import LaneCashTerms

namespace Program.LaneCashRelease
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashOracle (mid names row)
open LaneCashInspect (Selected)
open LaneCashSnapshot (Canonical)
open LaneCashSite (Site)
open LaneCashWindow (Window)
open LaneCashProvision (Original)
open LaneCashBank (Bank)
open LaneCashWithdraw (Addresses)
open Governance (Env)
open CollectPoolLocator (Layout)
open CollectSelected (Found)
open LaneCashTerms (Reads)
open LaneCashPayRun (Refusal)
variable {s t u : SvmState} {ctx ip m r l b n keyPtr : Ptr} {e : Env} {a : Accounts}
    {rows : List Raw} {older : List Key} {st price : Raw} {keys : RiskWire.Keys} {f : Found}
    {D : Layout} {req : Request}

theorem carry (sel : Selected s t ctx ip rows older e a keys f st price)
    (original : Original D s ctx m ip r keyPtr a) (room : 800 ≤ s.stackSp.toNat) :
    Original D t ctx m ip r keyPtr a := by
  have effect := sel.records.found.effect
  have depth := effect.level
  have below := original.below
  obtain ⟨low,start,mid,key,last,_⟩ := original.bounds
  have above := effect.above below (by omega)
  have off : (ctx+16).toNat = ctx.toNat+16 := u64_add_ofNat_toNat_noWrap (k:=16) (by omega)
  have ptr : t.readU64 (ctx+16) = s.readU64 (ctx+16) :=
    MemBytes.readU64_of_mem_eq (by omega)
      (fun j _ _ => effect.keep j (by omega) (.inl (by omega)))
  exact ⟨original.bounds,by omega,by omega,original.shape,ptr.trans original.ptr,
    FundEvent.move original.key (fun j _ _ => above j (by omega)),
    FundEvent.move original.record (fun j _ _ => above j (by omega)),
    FundEvent.move original.margin (fun j _ _ => above j (by omega)),
    FundEvent.move original.position (fun j _ _ => above j (by omega))⟩

def Execution (D : Layout) (s : SvmState) (ctx m ip l b r n : Ptr) (a : Accounts)
    (rows : List Raw) (older : List Key) (e : Env) (req : Request) :=
  (∃ plan u, LaneCashPlan.plan e a rows req = some plan ∧
    LaneCash.withdraw ctx m ip l b r n s = .ok () u ∧
    (LaneCashEvents.changed a plan = true → LaneCashEvents.revision a < 2^64) ∧
    ∃ t, CollectView.Effect s t ctx 192 ∧ LaneCashApplied.Applied D t u ctx m ip a rows plan older) ∨
  ((LaneCashPlan.plan e a rows req = none ∨ ¬LaneCashEvents.revision a < 2^64) ∧
    Refusal s (LaneCash.withdraw ctx m ip l b r n))

theorem decision (site : Site s ctx ip rows older e a keys) (canonical : Canonical rows keys)
    (room : 800 ≤ s.stackSp.toNat) (bank : Bank D s ctx rows older) (window : Window D rows)
    (original : Original D s ctx m ip r keyPtr a) (reads : Reads s ctx ip l b a)
    (svc : ∀ t f st price, Selected s t ctx ip rows older e a keys f st price →
      Addresses D s t ctx m ip l b r keyPtr n a rows (row a price) (names keys) older e)
    (dir : req.into = false) (amount : req.amount = n.toNat) :
    Execution D s ctx m ip l b r n a rows older e req := by
  rcases LaneCashSnapshot.decision site canonical with ⟨t,f,st,price,sel⟩|bad
  · have found := sel.records.found
    have terms := LaneCashTerms.inputs sel reads bank.low (by omega)
    have after := carry sel original room
    have visits := LaneCashSite.visits found bank
    rcases LaneCashWithdraw.decision sel.op found.effect.trace terms after visits window
        (svc t f st price sel) dir amount sel.ok.1 with ⟨plan,u,ok,op,result,rev⟩|no
    · exact Or.inl ⟨plan,u,ok,op,rev,t,found.effect,result⟩
    · exact Or.inr no
  · exact Or.inr ⟨Or.inl (LaneCashMissing.unavailable bad dir),
      LaneCashMissing.early bad.2 m l b r n⟩

end Program.LaneCashRelease
