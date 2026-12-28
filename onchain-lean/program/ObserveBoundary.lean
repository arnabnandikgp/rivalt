import ObserveFundRead
import ObserveRetain

namespace Program.ObserveBoundary
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage ObserveWrite ObserveProject

/-! The first 72 bytes of the variable suffix are the last eligible
boundary observation. Only the final 16 bytes change on a late refresh. -/

variable {s t : SvmState} {ap fp : Ptr} {a : Raw} {xs : Bytes} {off : Nat}

theorem putField (b : Block 283 s t fp xs) (snap : BytesAt s ap a.data)
    (sep : ap.toNat+a.data.length ≤ fp.toNat) (i : Nat) (fit : i+8 ≤ a.data.length)
    (off j : Nat) (room : off+j+8 ≤ 283) :
    Block 283 s (t.writeU64 (fp+UInt64.ofNat off+UInt64.ofNat j)
      (t.readU64 (ap+UInt64.ofNat i))) fp (Wire.put xs (off+j) (field a i 8)) := by
  obtain ⟨input,len⟩ := RegisterWrite.slice snap i 8 fit (by decide)
  rw [UInt64.add_assoc,← UInt64.ofNat_add]
  exact b.word input len _ room (beforePtr snap sep _ _ fit (by decide))

theorem putNow (b : Block 283 s t fp xs) (now : UInt64) (off j : Nat) (room : off+j+8 ≤ 283) :
    Block 283 s (t.writeU64 (fp+UInt64.ofNat off+UInt64.ofNat j) now)
      fp (Wire.put xs (off+j) (encode 8 now.toNat)) := by
  rw [UInt64.add_assoc,← UInt64.ofNat_add]
  exact b.step _ (by rw [width];exact room) (StoreImage.word b.out.data _ now (by rw [b.full];exact room))

def boundary (a : Raw) (now : UInt64) :=
  field a 135 16 ++ field a 127 8 ++ encode 8 now.toNat ++ field a 79 40

theorem split (a : Raw) (now : UInt64) :
    boundary a now = field a 135 8 ++ field a 143 8 ++ field a 127 8 ++ encode 8 now.toNat ++
      field a 79 8 ++ field a 87 8 ++ field a 95 8 ++ field a 103 8 ++ field a 111 8 := by
  have add (i n : Nat) : field a i (8+n) = field a i 8 ++ field a (i+8) n := by
    rw [field,List.take_add,List.drop_drop];rfl
  rw [boundary,add 135 8,add 79 32,add (79+8) 24,add (79+8+8) 16,add (79+8+8+8) 8]
  simp only [List.append_assoc,Nat.reduceAdd]

def save (a dest now : Ptr) : SolanaM Unit := do
  storeU64 dest 0 (← loadU64 a 135)
  storeU64 dest 8 (← loadU64 a 143)
  storeU64 dest 16 (← loadU64 a 127)
  storeU64 dest 24 now
  storeU64 dest 32 (← loadU64 a 79)
  storeU64 dest 40 (← loadU64 a 87)
  storeU64 dest 48 (← loadU64 a 95)
  storeU64 dest 56 (← loadU64 a 103)
  storeU64 dest 64 (← loadU64 a 111)

theorem onTime (im : BytesAt s fp xs) (sz : xs.length = 283) (snap : BytesAt s ap a.data)
    (len : a.data.length = 243) (sep : ap.toNat+243 ≤ fp.toNat)
    (room : off+88 ≤ 283) (now : UInt64) :
    ∃ post, save ap (fp+UInt64.ofNat off) now s = .ok () post ∧
      Block 283 s post fp (Wire.put xs off (boundary a now)) := by
  have apart : ap.toNat+a.data.length ≤ fp.toNat := by omega
  have b0 : Block 283 s s fp xs := ⟨sz,im,fun _ _ => rfl,rfl⟩
  have b1 := putField b0 snap apart 135 (by omega) off 0 (by omega)
  rw [Nat.add_zero] at b1
  have b2 := putField b1 snap apart 143 (by omega) off 8 (by omega)
  rw [adjacent _ _ _ _ _ (by simp [field,len]) (by omega)] at b2
  have b3 := putField b2 snap apart 127 (by omega) off 16 (by omega)
  rw [adjacent _ _ _ _ _ (by simp [field,len]) (by omega)] at b3
  have b4 := putNow b3 now off 24 (by omega)
  rw [adjacent _ _ _ _ _ (by simp [field,len]) (by omega)] at b4
  have b5 := putField b4 snap apart 79 (by omega) off 32 (by omega)
  rw [adjacent _ _ _ _ _ (by simp [field,len,width]) (by omega)] at b5
  have b6 := putField b5 snap apart 87 (by omega) off 40 (by omega)
  rw [adjacent _ _ _ _ _ (by simp [field,len,width]) (by omega)] at b6
  have b7 := putField b6 snap apart 95 (by omega) off 48 (by omega)
  rw [adjacent _ _ _ _ _ (by simp [field,len,width]) (by omega)] at b7
  have b8 := putField b7 snap apart 103 (by omega) off 56 (by omega)
  rw [adjacent _ _ _ _ _ (by simp [field,len,width]) (by omega)] at b8
  have b9 := putField b8 snap apart 111 (by omega) off 64 (by omega)
  rw [adjacent _ _ _ _ _ (by simp [field,len,width]) (by omega)] at b9
  rw [split]
  exact ⟨_,rfl,b9⟩

def latest (dest now clock : Ptr) : SolanaM Unit := do
  storeU64 dest 72 now
  storeU64 dest 80 (← loadU64 clock 0)

theorem recorded {clock : Ptr} (b : Block 283 s t fp xs)
    (sep : clock.toNat+8 ≤ fp.toNat) (room : off+88 ≤ 283) (now : UInt64) :
    ∃ post, latest (fp+UInt64.ofNat off) now clock t = .ok () post ∧
      Block 283 s post fp (Wire.put xs (off+72)
        (encode 8 now.toNat ++ encode 8 (s.readU64 clock).toNat)) := by
  have bound := fp.toNat_lt
  have slot : BytesAt s clock (encode 8 (s.readU64 clock).toNat) :=
    ⟨by rw [width];omega,Output.word64 rfl⟩
  have b1 := putNow b now off 72 (by omega)
  have b2 := b1.word slot (width ..) (off+80) (by omega) (.inr sep)
  rw [adjacent _ _ _ _ _ (by rw [width,Nat.add_assoc]) (by rw [b.full];omega),
    UInt64.ofNat_add off 80,← UInt64.add_assoc] at b2
  refine ⟨_,?_,b2⟩
  simp only [latest,Bind.bind,SolanaM.bind,storeU64,rawStoreU64,loadU64,rawLoadU64,UInt64.add_zero]
  rfl

theorem compare (now limit : UInt64) (pos : 0 ≤ now.toBitVec.toInt) :
    (limit < 0x8000000000000000 && now <= limit) = true ↔ now.toBitVec.toInt ≤ limit.toBitVec.toInt := by
  have low := now.toNat_lt
  have high := limit.toNat_lt
  simp only [BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec,Bool.and_eq_true,decide_eq_true_eq,
    UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,show (0x8000000000000000:UInt64).toNat = 2^63 by rfl] at *
  omega

theorem value (now : UInt64) (pos : 0 ≤ now.toBitVec.toInt) :
    now.toNat = (now.toBitVec.toInt % 2^64).toNat := by
  have n := now.toNat_lt
  simp only [BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec] at pos ⊢
  omega

end Program.ObserveBoundary
