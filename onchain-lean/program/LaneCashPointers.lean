import LaneCashRelease

namespace Program.LaneCashPointers
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts market money)
open LaneCashPlan (out)
open LaneCashOracle (mid)
open LaneCashInspect (Selected)
open LaneCashProvision (Original)
open LaneCashAttach (Before)
open Governance (Env)
open Portfolio (Row)
open CollectPoolLocator (Layout)
open CollectSelected (Found)
open LaneCashInvoice (Provider)
open CollectShardCheck (Links)
open LaneCashProvisional (slot)
variable {s t u : SvmState} {ctx ip m r keyPtr : Ptr} {e : Env} {a : Accounts} {rows : List Raw}
    {older : List Key} {st price : Raw} {keys : RiskWire.Keys} {f : Found} {D : Layout}
    {v : SvmState} {x : Row} {y : LaneCashMove.Funds} {used : List Key}

/-- The market address and ledger service both use these two pointers.
Neither is part of either provisional cash write. -/
structure Pointers (s : SvmState) (ctx m ip : Ptr) : Prop where
  program : ip.toNat+157 ≤ (s.readU64 ctx).toNat
  domain : (AccountView.keyPtr (s.readU64 (ctx+8))).toNat+32 ≤ m.toNat

theorem required (ok : Provider s ctx ip rows used e a) :
    0x400000000 ≤ (s.readU64 ctx).toNat := by
  obtain ⟨_,_,_,svc⟩ := ok
  exact svc.links.id.above

theorem moved (sel : Selected s t ctx ip rows older e a keys f st price)
    (original : Original D t ctx m ip r keyPtr a) (pointers : Pointers s ctx m ip)
    (outcome : LaneCashReleased.Output t u ctx x (money a))
    (write : LaneCashDebit.Effect u v m ip a (out a x y none used))
    (before : Before D v ctx m ip r keyPtr a x y used) :
    Links v ctx (ip+53) e a.domain.account.key (mid a) := by
  have site := sel.records.site
  have snap := sel.records.found.effect
  have low := site.view.lo
  obtain ⟨space,start,midpoint,key,last,_⟩ := original.bounds
  have bridge (j : Ptr) (ge : ctx.toNat ≤ j.toNat)
      (quiet : j.toNat < ctx.toNat+16 ∨ 0x400000000 ≤ j.toNat)
      (no : j.toNat < m.toNat ∨ ip.toNat+157 ≤ j.toNat) : v.mem j = s.mem j := by
    have one := original.below
    have same := write.accounts.frame j
      (by rw [LaneCashProvisional.ms original.shape];unfold inSpanNat;omega)
      (by rw [LaneCashProvisional.ps original.shape];unfold inSpanNat;omega)
    exact same.trans ((outcome.keep j (by omega) (by omega) (by omega) (by omega) (by omega)).trans
      (snap.keep j (by omega) (by omega)))
  have prog : v.readU64 ctx = s.readU64 ctx := MemBytes.readU64_of_mem_eq (by omega)
    (fun j _ _ => bridge j (by omega) (by omega) (by omega))
  have off : (ctx+8).toNat = ctx.toNat+8 := u64_add_ofNat_toNat_noWrap (k:=8) (by omega)
  have dom : v.readU64 (ctx+8) = s.readU64 (ctx+8) := MemBytes.readU64_of_mem_eq (by omega)
    (fun j _ _ => bridge j (by omega) (by omega) (by omega))
  have pos : (ip+53).toNat = ip.toNat+53 := u64_add_ofNat_toNat_noWrap (k:=53)
    (by have := r.toNat_lt;omega)
  refine ⟨?_,?_,?_,by omega,by have := r.toNat_lt;omega⟩
  · rw [prog]
    have lo : 0x400000000 ≤ (s.readU64 ctx).toNat := site.id.above
    have hi := pointers.program
    exact ⟨site.id.above,FundEvent.move site.id.bytes
      (fun j _ _ => bridge j (by omega) (by omega) (by omega))⟩
  · rw [dom]
    have lo : 0x400000000 ≤ (AccountView.keyPtr (s.readU64 (ctx+8))).toNat := site.domain.above
    have hi := pointers.domain
    refine ⟨site.domain.above,FundEvent.move site.domain.bytes ?_⟩
    intro j ge lt
    rw [width] at lt
    exact bridge j (by omega) (by omega) (by omega)
  · have same := LaneCashProvisional.fieldAt original.shape (out a x y none used)
      53 4 (by decide) (by decide)
    have read := read32 before.position 53 (by rw [LaneCashProvisional.ps original.shape];decide)
    change (v.readU32 (ip+53)).toNat = decode (Governance.field (slot a (out a x y none used)) 53 4) at read
    rw [same,original.shape.market] at read
    rw [mid,← read,UInt32.ofNat_toNat]

end Program.LaneCashPointers
