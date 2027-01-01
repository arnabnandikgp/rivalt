import CancelCrossPostFrame

namespace Program.CancelCrossPostRead
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open PlacementMarketMove (slot)
open PackedBytes (atOffset)
open IndividualRead (terms Codec)
open CancelCrossResult (allowed written)
variable {s t u : SvmState} {m r p q held total revision code : Ptr}
    {ma rec old : Raw} {i : Nat} {expired done : Bool}
open CancelCrossPostInput (Input)
open CancelCrossPost (write)
open CancelSave (signal)
open CollectSequence (bind refused)

open CancelCrossPostFrame (receipt)
open CancelCrossInput (reserved orders)
open CancelFinal (after)

structure Readback (s t : SvmState) (m r : Ptr) (i : Nat) (ma rec : Raw)
    (held total : Ptr) : Prop where
  released : (t.readU64 (slot m i+84)).toNat + held.toNat = reserved ma i
  count : (t.readU32 (slot m i+92)).toNat + 1 = orders ma i
  generation : t.readU64 (slot m i+76) = s.readU64 (slot m i+76)
  aggregate : t.readU64 (m+91) = total
  margin : (t.readU64 (m+101)).toNat = Wire.read ma.data 101 8+1
  execution : (t.readU64 (r+108)).toNat = Wire.read rec.data 108 8+1
  nonce : t.readU64 (r+116) = s.readU64 (r+116)

theorem transfer (out : CancelCrossFrame.Effect s u m r i ma rec held total)
    (posted : CancelPosted.Posted u t p old revision total expired false)
    (input : CancelCrossInput.Input s m r i ma rec)
    (sep : r.toNat+124 ≤ p.toNat) (low : s.stackSp.toNat ≤ m.toNat) :
    Readback s t m r i ma rec held total := by
  have apart := input.apart
  have hi := CancelCrossStage.room input
  have pos := input.pos
  have fit := input.fit
  have unchanged (x : Ptr) (above : m.toNat ≤ x.toNat) (below : x.toNat+8 ≤ p.toNat) :
      t.readU64 x = u.readU64 x := by
    have bound := p.toNat_lt
    exact MemBytes.readU64_of_mem_eq (by omega)
      (fun z ge lt => posted.receipt.kept z (by rw [out.level];omega) (by unfold inSpanNat;omega))
  have a : (slot m i+84).toNat = (slot m i).toNat+84 :=
    u64_add_ofNat_toNat_noWrap (k:=84) (by omega)
  have b : (slot m i+92).toNat = (slot m i).toNat+92 :=
    u64_add_ofNat_toNat_noWrap (k:=92) (by omega)
  have c : (slot m i+76).toNat = (slot m i).toNat+76 :=
    u64_add_ofNat_toNat_noWrap (k:=76) (by omega)
  have d : (m+91).toNat = m.toNat+91 := u64_add_ofNat_toNat_noWrap (k:=91) (by omega)
  have e : (m+101).toNat = m.toNat+101 := u64_add_ofNat_toNat_noWrap (k:=101) (by omega)
  have f : (r+108).toNat = r.toNat+108 := u64_add_ofNat_toNat_noWrap (k:=108) (by omega)
  have g : (r+116).toNat = r.toNat+116 := u64_add_ofNat_toNat_noWrap (k:=116) (by omega)
  constructor
  · rw [unchanged (slot m i+84) (by omega) (by omega),out.released]
  · have same : t.readU32 (slot m i+92) = u.readU32 (slot m i+92) :=
      MemBytes.readU32_of_mem_eq (by omega)
        (fun z ge lt => posted.receipt.kept z (by rw [out.level];omega) (by unfold inSpanNat;omega))
    rw [same,out.count]
  · rw [unchanged (slot m i+76) (by omega) (by omega),out.generation]
  · rw [unchanged (m+91) (by omega) (by omega),out.aggregate]
  · rw [unchanged (m+101) (by omega) (by omega),out.margin]
  · rw [unchanged (r+108) (by omega) (by omega),out.execution]
  · rw [unchanged (r+116) (by omega) (by omega),out.nonce]

variable (h : Input s m r i ma rec p q old)
include h
variable (ok : write m r (slot m i) p q revision held total expired done s = .ok () t)
include ok

theorem readback : Readback s t m r i ma rec held total := by
  have out := receipt h ok
  exact transfer out.cross out.posted h.cross h.apart h.above

/-- Liveness is checked first. Even the arithmetic alone rejects the old
revision, and any other accepted revision can release only zero. -/
theorem noRepeat (prior : Ptr) :
    CancelFunds.active q t = .err 6025 t ∧
    CancelFunds.release q revision prior t = .err 6025 t ∧
    ∀ expected amount u, CancelFunds.release q expected prior t = .ok amount u →
      amount = prior ∧ u = t := by
  have out := receipt h ok
  let dst := after old revision expired false
  have place : q = atOffset p (terms dst) := h.offset.trans
    (congrArg (atOffset p) out.posted.effect.offset.symm)
  have bound : terms dst+57 ≤ dst.data.length := by
    rw [out.posted.effect.length,out.posted.effect.offset]
    exact IndividualRead.room h.codec
  refine ⟨out.terminal,?_,?_⟩
  · rw [place]
    apply CancelDenied.denied out.posted.receipt.bytes bound
    intro allowed
    have eq := allowed.1
    rw [out.posted.effect.next] at eq
    have clash := congrArg (fun x : Ptr => x-revision) eq
    rw [UInt64.add_comm,UInt64.add_sub_cancel,UInt64.sub_self] at clash
    exact (by decide : (1 : Ptr) ≠ 0) clash
  · intro expected amount u op
    rw [place] at op
    obtain ⟨_,eq,same⟩ := (CancelFundsRead.released out.posted.receipt.bytes bound).mp op
    rw [out.posted.cleared,Nat.add_zero] at eq
    exact ⟨UInt64.toNat_inj.mp eq,same⟩

/-- Relate the supplied operands to the caller's successful checked release.
The cross-sum is exact even without a bound on the other markets' holds. -/
theorem reconciled (release : CancelFunds.release q revision (word ma 91) s = .ok total s)
    (operand : held = word ma 91-total) :
    held.toNat = RestingBalance.held old (terms old) ∧
    (t.readU64 (m+91)).toNat + held.toNat = (s.readU64 (m+91)).toNat ∧
    (t.readU64 (slot m i+84)).toNat + held.toNat = (s.readU64 (slot m i+84)).toNat ∧
    (t.readU64 (m+91)).toNat + (s.readU64 (slot m i+84)).toNat =
      (s.readU64 (m+91)).toNat + (t.readU64 (slot m i+84)).toNat := by
  have bound : terms old+57 ≤ old.data.length := by
    rw [h.length];exact IndividualRead.room h.codec
  rw [h.offset] at release
  obtain ⟨_,sum,_⟩ := (CancelFundsRead.released h.row bound).mp release
  have charge : held.toNat = RestingBalance.held old (terms old) := by
    rw [operand,u64_sub_toNat_noWrap (by omega)]
    omega
  have out := readback h ok
  have balance := out.released
  rw [out.aggregate,h.cross.aggregate,h.cross.funds]
  omega

end Program.CancelCrossPostRead
