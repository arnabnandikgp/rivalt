import PlacementIndividualAliasPosition
import PlacementCrossSibling

namespace Program.PlacementIndividualAliasSibling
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

open PlacementIndividualAliasBase (Base Rows high)
open PlacementCrossPosition (valid position cost price)

open PlacementCrossFlag (restrict idle clear)
open PlacementCrossSibling (handle record)

theorem flag (h : Base s t p xs len b m) (old : Rows t b (i+1) ys) (cap : i < 16)
    (op : restrict b.ctx (slot b.p i) a t = .ok () u) :
    Base s u p xs len b m ∧ Rows u b (i+1) ys := by
  have hi := high h
  have read : loadU8 a 213 t = .ok (t.readU8 (a+213)) t := rfl
  rw [restrict,bind read] at op
  split at op
  · rw [bind (clear h.margin h.size cap)] at op
    split at op
    · change SvmStep.ok () (t.writeU64 (b.ctx+16) 1) = .ok () u at op
      cases op
      let v := t.writeU64 (b.ctx+16) 1
      have x : (b.ctx+16).toNat = b.ctx.toNat+16 := u64_add_ofNat_toNat_noWrap (k:=16) (by omega)
      have y : (b.ctx+32).toNat = b.ctx.toNat+32 := u64_add_ofNat_toNat_noWrap (k:=32) (by omega)
      have keep (j : Ptr) (ex : j.toNat < b.ctx.toNat+16 ∨ b.ctx.toNat+24 ≤ j.toNat) :
          v.mem j = t.mem j := MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)
      have frame : Frame b t v 0 := ⟨rfl,fun j _ ex _ _ => keep j ex,rfl⟩
      have mask : v.readU64 (b.ctx+32) = t.readU64 (b.ctx+32) :=
        MemBytes.readU64_of_mem_eq (by omega) (fun j ge _ => keep j (by omega))
      exact ⟨PlacementIndividualAliasBase.unchanged h frame mask,
        PlacementCrossFrame.retained hi old.sums (fun j ge => keep j (by omega)),old.valid,old.limit⟩
    · cases op
      exact ⟨h,old⟩
  · cases op
    exact ⟨h,old⟩

theorem sibling (h : Base s t p xs len b m) (old : Rows t b i ys) (cap : i < 16)
    (room : 240 ≤ t.stackSp.toNat) (op : handle b.ctx (slot b.p i) t = .ok () u) :
    ∃ zs, Base s u p xs len b (m+192+cost b i) ∧ Rows u b (i+1) zs := by
  rw [handle,bind_ok_iff] at op
  obtain ⟨a,v,call,op⟩ := op
  obtain ⟨fr,bits,low,risk,im,width,rate⟩ :=
    PlacementIndividualAliasSnapshot.snapshot h.win (by omega) call
  obtain ⟨input,rows⟩ := PlacementIndividualAliasBase.lookup h old fr bits
  have depth := fr.level
  rw [bind_ok_iff,OwnerContext.one] at op
  obtain ⟨w,leg,op⟩ := op
  obtain ⟨good,base,prior,step⟩ :=
    PlacementIndividualAliasPosition.checked input rows (by omega) cap leg
  have image : BytesAt w a risk.data := FundEvent.move im (fun j ge _ =>
    step.keep j (by have := input.win.lo;have := high input;omega))
  have hi := high base
  have point := PlacementCrossFrame.pos hi
  have data := PlacementIndividualAliasPosition.fields base hi cap rate image width low
  have valid : ∀ x ∈ CollectRates.row b.m risk i :: ys, sound x = true := by
    intro x mem
    rcases List.mem_cons.mp mem with rfl | prev
    · exact PlacementPreview.soundIff.mpr ⟨good,(CollectRates.valid b.m risk i).mp rate⟩
    · exact prior.valid x prev
  have limit : (CollectRates.row b.m risk i :: ys).length ≤ i+1 := by
    rw [List.length_cons];have := prior.limit;omega
  obtain ⟨y,done,changed,out⟩ := PlacementExposure.other
    (by unfold PlacementArea.Space;omega) data prior.sums valid (by omega)
  rw [record,bind done] at op
  exact ⟨_,flag (PlacementIndividualAliasBase.update base changed) ⟨out,valid,limit⟩ cap op⟩

end Program.PlacementIndividualAliasSibling
