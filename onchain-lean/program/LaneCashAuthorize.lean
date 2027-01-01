import LaneCashRoute

namespace Program.LaneCashAuthorize
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts signed)
open LaneCashHost (clearing prepare)
open CollectSequence (bind refused)
open GovernInput (Frame)
open BankWire (message)
open LaneCashSerial (fixedRows Input)
open LaneCashCurrent (Front)
open LaneCashFixed (View passive)
open LaneCashFixedLookup (Passive)
open LaneCashFixedGuard (accounts)
open LaneCashOpen (run)
open LaneCashRoute (openCall)
variable {s t u : SvmState} {a : Accounts} {rt : LaneCashHost.Runtime} {p len : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {i : Nat} {code : Ptr} {msg : Bytes}
    {rows : List Raw}

structure Services (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (rt : LaneCashHost.Runtime) : Prop where
  passive : Passive s p xs
  program : Address.Stored s (OwnerPair.program p xs len) (clearing rt).clearing
  maker : LaneCashBookGuard.Services s p (OwnerPair.program p xs len) xs (clearing rt)
  lookup : LaneCashFixedLookup.Services s p (OwnerPair.program p xs len) xs rt

theorem noPlan (bad : ¬Front (clearing rt) a msg) : prepare rt a rows msg = none := by
  cases op : prepare rt a rows msg with
  | none => rfl
  | some plan => exact (bad (LaneCashCurrent.necessary op).1).elim

theorem decision (view : View s p len (OwnerPair.program p xs len) xs (clearing rt))
    (svc : Services s p len xs rt) :
    (∃ t, openCall p len xs s = .ok () t ∧ Frame s t 824 ∧
      Front (clearing rt) (fixedRows s p xs) (message s p xs len)) ∨
    (∃ code t, openCall p len xs s = .err code t ∧ traceOf t = traceOf s ∧
      ¬ Front (clearing rt) (fixedRows s p xs) (message s p xs len)) := by
  have spec := LaneCashFixedGuard.spec view svc.lookup svc.passive svc.maker
  rcases LaneCashRoute.selected view.wire with ⟨ok,hit⟩|⟨code,err,no⟩
  · rw [openCall,bind ok]
    cases check : accounts p (OwnerPair.program p xs len) xs s with
    | err code t =>
      have tr := LaneCashQuiet.guards p (OwnerPair.program p xs len) xs s
      rw [check] at tr
      refine Or.inr ⟨code,t,refused check _,tr,?_⟩
      intro good
      obtain ⟨u,run⟩ := spec.iff.mpr good.2
      rw [check] at run
      contradiction
    | ok val t =>
      cases val
      have frame := spec.frame t check
      rw [bind check,LaneCashRoute.directed view.wire frame hit]
      split
      · next sig => exact Or.inl ⟨t,rfl,frame,sig,spec.iff.mp ⟨t,check⟩⟩
      · next sig => exact Or.inr ⟨_,t,rfl,frame.trace,fun good => sig good.1⟩
  · refine Or.inr ⟨code,s,by rw [openCall,refused err],rfl,?_⟩
    intro good
    have sig := good.1
    simp only [signed,Bool.and_eq_true,beq_iff_eq] at sig
    exact no sig.1.1

theorem view (h : Input s p len xs keys) (svc : Services s p len xs rt)
    (space : 824 ≤ s.stackSp.toNat) :
    View s p len (OwnerPair.program p xs len) xs (clearing rt) := by
  have lo := h.enough
  have all := LaneCashSerial.distinct h
  rw [LaneCashSerial.full lo,List.map_append,List.nodup_append] at all
  exact ⟨h.wire,lo,fun i hi => h.witness.original _ (by omega),all.1,svc.program,space⟩

end Program.LaneCashAuthorize
