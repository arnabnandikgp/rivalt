import LaneCashMakerGuard
import BankObservationInputs

namespace Program.LaneCashFixedLookup
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashHost (clearing)
open GovernInput (Frame keyAfter compose)
open GovernCheck (Spec Derives)
open BankTable (record)
open LaneCashRuntime (Domain Risk domainEnv riskEnv domainSeeds layoutSeeds derives)
open LaneCashFixed (View raw passive)
open BankObserved (Checked initial)
variable {s t u : SvmState} {rt : LaneCashHost.Runtime} {p len pid d layout : Ptr}
    {xs : List SerializedAccSpec} {i n : Nat} {x : Raw} {e : FirmRule.Env}

structure Services (s : SvmState) (p pid : Ptr) (xs : List SerializedAccSpec)
    (rt : LaneCashHost.Runtime) : Prop where
  domain : (record s p xs 1).data.length = 82 →
    GovernLookup.domainResult s (accPtr p xs 1) pid =
      rt.address (domainSeeds (record s p xs 1) ++ [[byte (record s p xs 1) 9]])
  layout : ∀ t, Frame s t 640 → (record s p xs 7).data.length = 64 →
    RegisterLookup.layoutResult t (accPtr p xs 7) pid =
      rt.address (layoutSeeds (record s p xs 7) ++ [[byte (record s p xs 7) 9]])
  execution : ∀ t, Frame s t 640 → (record s p xs 7).data.length = 64 →
    (record s p xs 8).data.length = 124 → ∀ u, Register.layout (accPtr p xs 7) pid t = .ok () u →
      BankReleaseExec.response u (accPtr p xs 5) (accPtr p xs 8) pid =
        rt.address (BankReleaseExec.seeds (record s p xs 5) ++ [[byte (record s p xs 8) 9]])

structure Passive (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) : Prop where
  domain : (record s p xs 1).executable = false
  position : (record s p xs 5).executable = false
  layout : (record s p xs 7).executable = false
  execution : (record s p xs 8).executable = false

theorem width {n : Ptr} (im : MakerHeader.Image s p x) (ok : Checked s p pid n) :
    x.data.length = n.toNat := by
  have len : (UInt64.ofNat x.data.length).toNat = x.data.length := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt im.fit]
  have eq := (OwnerAdmission.readLength im.info _ len.symm).symm.trans ok.size
  rw [← eq,len]

theorem impossible {op : SolanaM Unit} {P : Prop}
    (fail : ∀ t, op s = .ok () t → False) (bad : ¬P) : Spec s (op s) n P :=
  ⟨⟨fun ⟨_,ok⟩ => (fail _ ok).elim,fun ok => (bad ok).elim⟩,fun _ ok => (fail _ ok).elim⟩

variable (v : View s p len pid xs (clearing rt)) (svc : Services s p pid xs rt)
    (no : Passive s p xs)
include v svc no

theorem domain :
    Spec s (Create.domainRecord (accPtr p xs 1) pid s) 88
      (Domain (clearing rt) (record s p xs 1)) := by
  have space := v.space
  by_cases size : (record s p xs 1).data.length = 82
  · have input := passive v (initial s) (i:=1) (by decide) no.domain
    have ans : Derives (domainEnv rt (record s p xs 1)) (record s p xs 1)
        (domainSeeds (record s p xs 1)) (GovernLookup.domainResult s (accPtr p xs 1) pid) :=
      derives rfl (svc.domain size)
    exact GovernCheck.change (CreateMargin.checked (e:=domainEnv rt (record s p xs 1))
      ⟨input,size,v.program,by omega,ans⟩) (LaneCashRuntime.domain no.domain)
  · apply impossible
    · intro t ok
      exact size (width (raw v (initial s) (by decide)) (BankObservationInputs.domain (by omega) ok).1)
    · simp only [Domain,FirmWriteRule.record,Bool.and_eq_true,beq_iff_eq]
      grind only

theorem riskSpec (fr : Frame s t 640) (full : (record s p xs 5).data.length = 157) :
    Spec t (Release.records (accPtr p xs 5) (accPtr p xs 7) (accPtr p xs 8)
      (accPtr p xs 1) pid t) 184
      (Risk (clearing rt) (record s p xs 1) (record s p xs 5) (record s p xs 7)
        (record s p xs 8)) := by
  have space := v.space
  have depth := fr.level
  by_cases sizes : (record s p xs 7).data.length = 64 ∧ (record s p xs 8).data.length = 124
  · let env := riskEnv rt (record s p xs 7) (record s p xs 8)
    apply GovernCheck.change (BankReleaseRisk.checked (e:=env) (d:=record s p xs 1)
      (passive v fr (by decide) no.execution) (passive v fr (by decide) no.position)
      (passive v fr (by decide) no.layout) (raw v fr (i:=1) (by decide)).info.address
      (keyAfter v.program fr) sizes.2 full sizes.1 (by omega)
      (derives LaneCashRuntime.layoutEq (svc.layout t fr sizes.1))
      (fun u op => derives LaneCashRuntime.execEq (svc.execution t fr sizes.1 sizes.2 u op)))
    exact LaneCashRuntime.riskRule no.layout no.execution
  · apply impossible
    · intro u ok
      obtain ⟨lay,⟨w,f,exe⟩,_⟩ := BankReleaseRecords.result (by omega) ok
      exact sizes ⟨width (raw v fr (i:=7) (by decide)) lay,
        width (raw v (compose fr f) (i:=8) (by decide)) exe⟩
    · simp only [Risk,FirmWriteRule.record,Bool.and_eq_true,beq_iff_eq]
      grind only

end Program.LaneCashFixedLookup
