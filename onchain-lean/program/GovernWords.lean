import GovernRisk

namespace Program.GovernWords
variable {full : LeanSVM.Ptr}
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents
open OwnerAdmission (Meta storedAfter metaAfter)
open GovernInput GovernRoute GovernCheck
open OwnerPair (message program)
open GovernRisk

/-! The request and two authorization records determine all guard
inputs, including fields near the end of the snapshot. -/

structure Views (s : SvmState) (mp sp ap ip : Ptr) (m st a : Raw) (ix : Bytes) : Prop where
  market : BytesAt s mp m.data
  state : BytesAt s sp st.data
  risk : BytesAt s ap a.data
  input : BytesAt s ip ix
  ms : m.data.length = 83
  ss : st.data.length = 51
  rs : a.data.length = 243
  len : ix.length = 18
  first : mp.toNat+83 ≤ sp.toNat
  last : sp.toNat+51 ≤ ap.toNat
  above : s.stackSp.toNat ≤ mp.toNat
  room : 144 < s.stackSp.toNat
  below : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  align : s.stackSp.toNat % 8 = 0

theorem views {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {g p d m st a : Raw} {ix : Bytes} {t : SvmState}
    (link : Linked s i xs full e g p d m st a ix) (f : Frame s t 360) :
    Views t (data i xs 3) (data i xs 4) (data i xs 5) (message i xs) m st a ix := by
  have level := f.level
  have above : s.stackSp.toNat ≤ (data i xs 3).toNat := link.shared.market.above
  have first := link.shared.apart
  have last := link.beforeRisk
  have tail := link.beforeIx
  have room := link.room
  have under := link.below
  have align := link.aligned
  exact ⟨(after link.shared.market f).bytes,(after link.shared.status f).bytes,
    (after link.account f).bytes,keepInput link.shared.input (by omega) (below f),
    link.shared.ms,link.shared.ss,link.size,link.length,first,last,
    by omega,by omega,by omega,by omega⟩

variable {s : SvmState} {mp sp ap ip : Ptr} {m st a : Raw} {ix : Bytes}

theorem layout (im : Views s mp sp ap ip m st a ix) : GovernRevision.Layout mp sp ap := by
  have x := im.first
  have y := im.last
  have z := im.risk.fits
  rw [im.rs] at z
  have m81 : (mp+81).toNat = mp.toNat+81 := u64_add_ofNat_toNat_noWrap (k := 81) (by omega)
  have s42 : (sp+42).toNat = sp.toNat+42 := u64_add_ofNat_toNat_noWrap (k := 42) (by omega)
  have a169 : (ap+169).toNat = ap.toNat+169 := u64_add_ofNat_toNat_noWrap (k := 169) (by omega)
  have a179 : (ap+179).toNat = ap.toNat+179 := u64_add_ofNat_toNat_noWrap (k := 179) (by omega)
  have a230 : (ap+230).toNat = ap.toNat+230 := u64_add_ofNat_toNat_noWrap (k := 230) (by omega)
  constructor <;> simp only [GovernRevision.apart,m81,s42,a169,a179,a230] <;> omega

theorem image (im : Views s mp sp ap ip m st a ix) : GovernRevision.Image s mp sp ap ip m st a ix := by
  have ms := im.ms
  have ss := im.ss
  have rs := im.rs
  have len := im.len
  exact ⟨AccountImage.asByte im.state 50 (by omega),OwnerRead.wordAt im.state 42 (by omega),
    OwnerMove.arg im.input (by omega),OwnerRead.read16 im.market 81 (by omega),
    OwnerRead.read16 im.market 79 (by omega),OwnerRead.wordAt im.risk 169 (by omega),
    OwnerRead.read16 im.risk 177 (by omega),OwnerRead.read16 im.risk 179 (by omega),
    OwnerRead.wordAt im.risk 230 (by omega),AccountImage.asByte im.risk 213 (by omega),
    OwnerRead.read16 im.input 16 (by omega)⟩

def Allowed (m st a : Raw) (ix : Bytes) : Prop :=
  let bps := read ix 16 2
  byte st 50 = 2 ∧ word st 42 = OwnerMove.amount ix ∧ word a 169 = OwnerMove.amount ix ∧
  read a.data 177 2 = read m.data 79 2 ∧ read a.data 179 2 = read m.data 81 2 ∧
  0 < word a 230 ∧ byte a 213 = 0 ∧ bps ≠ read m.data 81 2 ∧ bps < 10000 ∧ bps ≤ read m.data 79 2

theorem guard (im : Views s mp sp ap ip m st a ix) :
    GovernRevision.permitted s mp sp ap ip = true ↔ Allowed m st a ix := by
  have h := image im
  have nz : word a 230 ≠ 0 ↔ 0 < word a 230 := by
    rw [Ne,← UInt64.toNat_inj,UInt64.lt_iff_toNat_lt,UInt64.toNat_zero]
    omega
  simp only [GovernRevision.permitted,Allowed,OwnerMove.amount,Bool.and_eq_true,beq_iff_eq,bne_iff_ne,
    h.revision,h.expected,h.riskRev,h.current,h.counter,h.hold,nz,decide_eq_true_eq,
    UInt16.lt_iff_toNat_lt,UInt16.le_iff_toNat_le,show (10000:UInt16).toNat = 10000 by rfl,and_assoc]
  simp only [Ne,← UInt16.toNat_inj,h.previous,h.initial,h.riskInitial,h.riskPrevious,h.requested]

end Program.GovernWords
