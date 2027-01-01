import PlacementIndividualAliasSnapshot
import PlacementCrossFrame

namespace Program.PlacementIndividualAliasBase
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open PlacementSeekMask (Original)
open PlacementBankTail (count)
variable {s t u v w z : SvmState} {ctx p len q acc buf pid n a : Ptr}
    {xs : List SerializedAccSpec} {m d i : Nat}

open PlacementIndividualAliasWindow (Window)
open CollectView (Effect)
open CollectRows (Book)
open PlacementCrossFrame (Frame)
open CollectSerialized (slot)
open Portfolio (Row)
open PlacementPreview (sound)
open PlacementAppend (Balance)
variable {b : Book} {ys : List Row} {risk : Raw} {target : Ptr}

/-- Only the original margin bytes, serialization bounds and current
three-word cursor are needed. No directory membership is assumed. -/
structure Base (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (b : Book) (m : Nat) : Prop where
  win : Window s t p xs len b.ctx m
  margin : BytesAt t b.p b.m.data
  size : b.m.data.length = 1698
  above : 0x400000000 ≤ b.p.toNat

structure Rows (t : SvmState) (b : Book) (i : Nat) (ys : List Row) : Prop where
  sums : Balance t (b.ctx+160) ys
  valid : ∀ x ∈ ys, sound x = true
  limit : ys.length ≤ i

variable (h : Base s t p xs len b m)
include h

theorem high : b.ctx.toNat+256 ≤ 0x400000000 :=
  Nat.le_trans h.win.hi h.win.view.bank.low

theorem carry (fr : Frame b t u d) (bits : Original xs (u.readU64 (b.ctx+32))) :
    Base s u p xs len b (m+d) := by
  have hi := high h
  have lo := h.win.lo
  have first := h.win.view.frame.level
  have last := fr.level
  have top := h.win.hi
  have mask := h.win.view
  have frame : GovernInput.Frame s u (m+d) := by
    refine ⟨by omega,?_,fr.trace.trans mask.frame.trace⟩
    intro j ge
    exact (fr.keep j (by omega) (by omega) (by omega) (by omega)).trans (mask.frame.keep j ge)
  refine ⟨⟨⟨mask.bank,frame,mask.many,mask.cap,?_,?_,mask.below,bits⟩,by omega,top⟩,
    FundEvent.move h.margin (fun j ge _ => fr.stable lo hi j (Nat.le_trans h.above ge)),
    h.size,h.above⟩
  · exact (fr.word lo hi 24 (by decide)).trans mask.size
  · exact (fr.word lo hi 152 (by decide)).trans mask.start

theorem unchanged (fr : Frame b t u d)
    (same : u.readU64 (b.ctx+32) = t.readU64 (b.ctx+32)) :
    Base s u p xs len b (m+d) := carry h fr (by rw [same];exact h.win.view.prior)

theorem lookup (old : Rows t b i ys) (fr : Effect t u b.ctx d)
    (bits : Original xs (u.readU64 (b.ctx+32))) :
    Base s u p xs len b (m+d) ∧ Rows u b i ys := by
  have lo := h.win.lo
  refine ⟨carry h (Frame.lookup fr) bits,?_,old.valid,old.limit⟩
  exact PlacementCrossFrame.retained (high h) old.sums (fun j ge => fr.keep j (by omega) (by omega))

theorem update (fr : PlacementArea.Frame t u (b.ctx+160)) : Base s u p xs len b m := by
  have hi := high h
  have pos := PlacementCrossFrame.pos hi
  have a : (b.ctx+32).toNat = b.ctx.toNat+32 := u64_add_ofNat_toNat_noWrap (k:=32) (by omega)
  have frame : Frame b t u 0 :=
    ⟨by rw [fr.level];rfl,fun j _ _ _ ex => fr.keep j (by omega),fr.quiet⟩
  have same : u.readU64 (b.ctx+32) = t.readU64 (b.ctx+32) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j _ lt => fr.keep j (.inl (by omega)))
  exact unchanged h frame same

end Program.PlacementIndividualAliasBase
