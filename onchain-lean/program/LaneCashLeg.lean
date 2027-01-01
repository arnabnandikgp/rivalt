import LaneCashIdleMigration
import CollectPosition
import BankWideTrace
import TickBefore

namespace Program.LaneCashLeg
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashProvisional (Shape)
open LaneCashPayRun (Refusal)
variable {s t u : SvmState} {ip q : Ptr} {a : Accounts}

theorem coefficient (p : Ptr) : BankTrace.Silent (Collect.coefficient p) := by
  unfold Collect.coefficient
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact BankTrace.require _ _

theorem quiet (slot size : Ptr) (short : Bool) : BankTrace.Silent (Collect.position slot size short) := by
  unfold Collect.position
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  iterate 2
    apply BankTrace.bind (coefficient _)
    intro
  split
  · iterate 2
      apply BankTrace.bind (fun _ => rfl)
      intro
    exact BankTrace.require _ _
  · iterate 3
      apply BankTrace.bind (fun _ => rfl)
      intro
    iterate 2
      apply BankTrace.bind (BankWideTrace.absolute _ _)
      intro
    iterate 7
      apply BankTrace.bind (fun _ => rfl)
      intro
    exact BankTrace.require _ _

def inspect (ip : Ptr) : SolanaM Unit := do
  let q ← loadU64 ip 57
  Collect.position (ip+53) (CollectLeg.size q) (CollectLeg.short q)

def spent (s : SvmState) (ip : Ptr) := CollectPosition.used (CollectLeg.size (s.readU64 (ip+57)))

theorem classify (im : BytesAt s ip a.position.data) (h : Shape a)
    (room : 48 ≤ s.stackSp.toNat) (above : s.stackSp.toNat ≤ ip.toNat) :
    (Portfolio.validLeg (Venue.Release.leg a.position) ∧
      ∃ t, inspect ip s = .ok () t ∧ GovernInput.Frame s t (spent s ip)) ∨
    (¬Portfolio.validLeg (Venue.Release.leg a.position) ∧ Refusal s (inspect ip)) := by
  have cap := im.fits
  have len := h.position
  have pos : (ip+53).toNat = ip.toNat+53 := u64_add_ofNat_toNat_noWrap (k:=53) (by omega)
  have space : CollectMagnitudes.Space s (ip+53) := ⟨room,by omega,by omega⟩
  let q := s.readU64 (ip+53+4)
  have spec := CollectPosition.checked space (CollectLeg.quantity q).1 (CollectLeg.quantity q).2
  have tr := quiet (ip+53) (CollectLeg.size q) (CollectLeg.short q) s
  rw [BankReleaseWindow.leg im len] at spec
  have eq : inspect ip s = Collect.position (ip+53) (CollectLeg.size q) (CollectLeg.short q) s := by
    unfold q
    rw [UInt64.add_assoc]
    rfl
  have size : spent s ip = CollectPosition.used (CollectLeg.size q) := by
    unfold q;rw [UInt64.add_assoc];rfl
  cases op : inspect ip s with
  | ok x t =>
    cases x
    have yes := eq.symm.trans op
    exact Or.inl ⟨spec.iff.mp ⟨_,yes⟩,t,rfl,size.symm ▸ spec.frame t yes⟩
  | err code t =>
    have fail := eq.symm.trans op
    rw [fail] at tr
    refine Or.inr ⟨?_,code,t,op,tr⟩
    intro good
    obtain ⟨u,ok⟩ := spec.iff.mpr good
    rw [fail] at ok
    contradiction

end Program.LaneCashLeg
