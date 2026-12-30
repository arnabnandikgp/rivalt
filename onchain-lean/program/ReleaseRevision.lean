import ReleaseChanged
import CollectLogFields

namespace Program.ReleaseRevision
open LeanSVM LeanSVM.Verify Venue Wire CashWire Governance OwnerImage TickRecord

/-! The location ends at byte 108. Updating it leaves the revision
intact. The event then reads the new revision and the original keys. -/
def record (rec : Raw) (loc : Bytes) (seq : Ptr) :=
  {rec with data := write64 (put rec.data 81 loc) 108 seq}

variable {s : SvmState} {r seq : Ptr} {rec d l : Raw} {loc : Bytes}

theorem previous (sz : rec.data.length = 124) (len : loc.length = 27) :
    word (update rec loc) 108 = word rec 108 := by
  unfold word update
  rw [disjointPut _ _ _ _ _ (by omega) (.inr (by omega))]

theorem bump (im : BytesAt s r (update rec loc).data) (sz : rec.data.length = 124)
    (len : loc.length = 27) :
    Owner.bump r 108 s = match Transfer.next (word rec 108) with
      | none => .err 6010 s
      | some next => .ok () (s.writeU64 (r+108) next) := by
  have count := TickRecord.size sz len
  have eq : s.readU64 (r+108) = word (update rec loc) 108 := OwnerRead.wordAt im 108 (by omega)
  rw [OwnerProof.bumpStep,eq,previous sz len]
  rfl

theorem written (im : BytesAt s r (update rec loc).data) (sz : rec.data.length = 124)
    (len : loc.length = 27) (seq : Ptr) :
    StoreImage.Updated s (s.writeU64 (r+108) seq) r (record rec loc seq).data ∧
    (record rec loc seq).data.length = 124 := by
  have count := TickRecord.size sz len
  exact ⟨StoreImage.word im 108 seq (by omega),
    (length64 (update rec loc).data 108 seq (by omega)).trans count⟩

def header (d l rec : Raw) (seq : Ptr) :=
  [34,32,7,3,69,125,186,105,7] ++ asBytes d.account.key ++ field l 42 4 ++
    field rec 79 2 ++ field rec 10 32 ++ encode 8 seq.toNat

theorem payload (sz : rec.data.length = 124) (len : loc.length = 27)
    (domain : key rec 42 = d.account.key) (market : field rec 75 4 = field l 42 4) (seq : Ptr) :
    ReleaseLogHeader.bytes (record rec loc seq) = header d l rec seq := by
  let base := put rec.data 81 loc
  have size : base.length = 124 := TickRecord.size sz len
  have eq : (record rec loc seq).data.take 81 = rec.data.take 81 := by
    have top := (overwrite base (encode 8 seq.toNat) 108 (by rw [width,size];decide)).2.1
    have low := (overwrite rec.data loc 81 (by omega)).2.1
    have eq := congrArg (List.take 81) top
    simp only [List.take_take,Nat.min_eq_left (by decide : 81 ≤ 108)] at eq
    exact eq.trans low
  have part (i n : Nat) (fit : i+n ≤ 81) :
      field (record rec loc seq) i n = field rec i n := by
    have h := congrArg (fun xs : Bytes => (xs.drop i).take n) eq
    simpa only [field,List.drop_take,List.take_take,Nat.min_eq_left (by omega : n ≤ 81-i)] using h
  have dom : field rec 42 32 = asBytes d.account.key := by
    obtain ⟨lt,enc⟩ := CollectLogFields.field rec.data 42 32 (by omega)
    rw [← domain,asBytes,key,BitVec.toNat_ofNat,Nat.mod_eq_of_lt (by exact lt)]
    exact enc
  have split : field rec 75 6 = field l 42 4 ++ field rec 79 2 := by
    rw [← market,field,field,field,show 6 = 4+2 by rfl,List.take_add,List.drop_drop]
  have rev : field (record rec loc seq) 108 8 = encode 8 seq.toNat := by
    have h := (overwrite base (encode 8 seq.toNat) 108 (by rw [width,size];decide)).2.2.1
    rw [width] at h
    exact h
  rw [ReleaseLogHeader.bytes,part 42 32 (by decide),dom,part 75 6 (by decide),split,
    part 10 32 (by decide),rev,header,← List.append_assoc]
  rfl

end Program.ReleaseRevision
