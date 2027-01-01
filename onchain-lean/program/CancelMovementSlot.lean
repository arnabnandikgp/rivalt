import CancelMovement
import CancelSlotWire
import PlacementDepartureMark

namespace Program.CancelMovementSlot
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementMemberDecision (kind Built)
open PlacementMemberSource (Source)
open TickMemberRead (orders)
open Venue.Release (leg)
open PlacementSite (Data origin site shard)
open BankReleaseMark (Mark)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {ctx a l r held dest : Ptr} {ip rec layout : Raw}

def count (ip : Raw) := Wire.read ip.data 145 4

def edit (ip : Raw) (held : Ptr) :=
  encode 8 ((word ip 137).toNat-held.toNat) ++ encode 4 (count ip-1)

def changed (ip : Raw) (held : Ptr) : Raw :=
  {ip with data := Wire.put ip.data 137 (edit ip held)}

theorem widthOf (ip : Raw) (held : Ptr) : (edit ip held).length = 12 := by
  rw [edit,List.length_append,width,width]

theorem preserved (size : ip.data.length = 157) (held : Ptr) :
    (changed ip held).data.length = 157 ∧ leg (changed ip held) = leg ip ∧
    word (changed ip held) 45 = word ip 45 ∧ word (changed ip held) 149 = word ip 149 := by
  have fits : 137+(edit ip held).length ≤ ip.data.length := by rw [widthOf,size];decide
  have before (i n : Nat) (lo : i+n ≤ 137) :
      Wire.read (changed ip held).data i n = Wire.read ip.data i n :=
    disjointPut _ _ _ _ _ fits (.inl lo)
  refine ⟨(overwrite _ _ _ fits).1.trans size,?_,?_,?_⟩
  · simp only [leg,RiskWire.signed,before 57 8 (by decide),before 65 16 (by decide),
      before 97 16 (by decide),before 113 16 (by decide),before 81 16 (by decide)]
  · rw [word,word,before 45 8 (by decide)]
  · unfold word
    rw [show Wire.read (changed ip held).data 149 8 = Wire.read ip.data 149 8 from
      disjointPut _ _ _ _ _ fits (.inr (by rw [widthOf];decide))]

theorem slot (im : BytesAt s a ip.data) (size : ip.data.length = 157)
    (ok : CancelSlot.change (a+53) held s = .ok () t) :
    StoreImage.Updated s t a (changed ip held).data ∧
      count (changed ip held)+1 = count ip ∧ t.stackSp = s.stackSp := by
  have fit := im.fits
  have add : (a+53).toNat = a.toNat+53 := u64_add_ofNat_toNat_noWrap (k:=53) (by omega)
  have pos : (a+UInt64.ofNat 137).toNat = a.toNat+137 := u64_add_ofNat_toNat_noWrap (by omega)
  have out := CancelSlotResult.stored (by omega) ok
  have sum := out.released
  have num := out.count
  have prev : s.readU64 (a+137) = word ip 137 := OwnerRead.wordAt im 137 (by omega)
  have old : (s.readU32 (a+145)).toNat = count ip := read32 im 145 (by omega)
  rw [UInt64.add_assoc] at sum num
  change (t.readU64 (a+137)).toNat + held.toNat = (s.readU64 (a+137)).toNat at sum
  change (t.readU32 (a+145)).toNat + 1 = (s.readU32 (a+145)).toNat at num
  rw [prev] at sum
  rw [old] at num
  have update : StoreImage.Updated s t a (changed ip held).data := by
    refine StoreImage.put im 137 (edit ip held) (by rw [widthOf,size];decide)
      (by rw [widthOf];decide) ?_ ?_ out.trace
    · refine Output.join (width ..) (Output.word64 ?_) ?_
      · change (t.readU64 (a+137)).toNat = _
        omega
      · rw [UInt64.add_assoc]
        exact Output.word32 (show (t.readU32 (a+145)).toNat = count ip-1 by omega)
    · intro z no
      rw [widthOf] at no
      exact out.keep z (by unfold inSpanNat at no;omega)
  have now : (t.readU32 (a+145)).toNat = count (changed ip held) :=
    read32 update.data 145 (by rw [(preserved size held).1];decide)
  rw [now] at num
  exact ⟨update,num,out.level⟩

theorem source (h : Source s ctx a ip) (ok : CancelSlot.change (a+53) held s = .ok () t) :
    Source t ctx a (changed ip held) := by
  obtain ⟨out,_,level⟩ := slot h.data h.size ok
  obtain ⟨size,legEq,_⟩ := preserved h.size held
  exact ⟨out.data,size,by rw [legEq];exact h.valid,by rw [level];exact h.room,
    by rw [level];exact h.low,h.apart⟩

end Program.CancelMovementSlot
