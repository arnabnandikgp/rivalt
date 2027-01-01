import CancelShapeWire
import PlaceTerms

namespace Program.CancelShape
open LeanSVM LeanSVM.Verify Venue Wire OwnerImage OwnerEvents
open CollectSequence (bind)
variable {s t : SvmState} {ix len : Ptr} {msg : Bytes} {packed : Bool}

/-! The local-unified IDL declares one u64 after the individual
selector and two after the packed selector, in revision then ID order.
Anchor 2.0.0-rc.2 emits wincode 0.6.3 config.deserialize with BORSH_CONFIG
for these arguments. That reader consumes the tuple prefix. -/

def selector (packed : Bool) : Bytes :=
  if packed then [169,251,86,194,52,141,106,144] else [139,138,134,69,220,77,7,214]

def Format (msg : Bytes) (packed : Bool) : Prop :=
  msg.take 8 = selector packed ∧ (if packed then 24 else 16) ≤ msg.length

def revision (msg : Bytes) : UInt64 := PlaceTerms.word msg 8
def id (msg : Bytes) : UInt64 := PlaceTerms.word msg 16

theorem encoded (packed : Bool) : encode 8 (tag packed).toNat = selector packed := by
  cases packed <;> decide

theorem fits (fmt : Format msg packed) : 16 ≤ msg.length := by
  have := fmt.2
  split at this <;> omega

theorem readRevision (im : BytesAt s ix msg) (fmt : Format msg packed) :
    loadU64 ix 8 s = .ok (revision msg) s := by
  rw [loadU64_ok_iff]
  exact ⟨(PlaceTerms.atWord im 8 (fits fmt)).symm,rfl⟩

theorem readId (im : BytesAt s ix msg) (fmt : Format msg true) :
    loadU64 ix 16 s = .ok (id msg) s := by
  rw [loadU64_ok_iff]
  exact ⟨(PlaceTerms.atWord im 16 fmt.2).symm,rfl⟩

theorem checked :
    decode ix len s = .ok packed t ↔
      s.readU64 ix = tag packed ∧ (if packed then 24 else 16 : Ptr) ≤ len ∧ t = s := by
  simp only [decode,bind_ok_iff,OwnerContext.one,require_ok_iff,loadU64_ok_iff,
    pure_ok_iff,UInt64.add_zero,decide_eq_true_eq,Bool.and_eq_true,beq_iff_eq]
  constructor
  · rintro ⟨_,⟨_,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨⟨eq,width⟩,rfl⟩,rfl,rfl⟩
    exact ⟨eq,by simpa only [beq_iff_eq] using width,rfl⟩
  · rintro ⟨eq,width,same⟩
    subst t
    have room : (8 : Ptr) ≤ len := by
      cases packed <;> exact UInt64.le_trans (by decide) width
    have pick : (s.readU64 ix == tag true) = packed := by
      rw [eq]
      cases packed <;> decide
    refine ⟨s,⟨room,rfl⟩,_,s,⟨rfl,rfl⟩,s,⟨?_,rfl⟩,pick.symm,rfl⟩
    rw [pick]
    exact ⟨eq,by simpa only [← pick,beq_iff_eq] using width⟩

theorem complete (im : BytesAt s ix msg) (size : len.toNat = msg.length) :
    decode ix len s = .ok packed t ↔ Format msg packed ∧ t = s := by
  have width : (if packed then 24 else 16 : Ptr).toNat =
      (if packed then 24 else 16 : Nat) := by cases packed <;> rfl
  rw [checked,UInt64.le_iff_toNat_le,width,size]
  by_cases enough : 8 ≤ msg.length
  · rw [AccountImage.tagEq im enough,encoded,Format,and_assoc]
  · have short : ¬(if packed then 24 else 16) ≤ msg.length := by split <;> omega
    simp only [Format,short,false_and,and_false]

theorem unchanged (ix len : Ptr) (s : SvmState) :
    (∃ b, decode ix len s = .ok b s) ∨ decode ix len s = .err Err.invalidInstructionData s := by
  unfold decode
  cases first : decide ((8:Ptr) ≤ len) with
  | false => exact .inr rfl
  | true =>
    have valid : SolanaM.require true Err.invalidInstructionData s = .ok () s := rfl
    have load : loadU64 ix 0 s = .ok (s.readU64 ix) s := by
      rw [loadU64_ok_iff,UInt64.add_zero];exact ⟨rfl,rfl⟩
    rw [bind valid,bind load]
    generalize s.readU64 ix = got
    cases (got == tag (got == tag true) && decide ((if got == tag true then 24 else 16 : Ptr) ≤ len))
    · exact .inr rfl
    · exact .inl ⟨_,rfl⟩

theorem invalid (im : BytesAt s ix msg) (size : len.toNat = msg.length)
    (bad : ∀ b, ¬Format msg b) :
    decode ix len s = .err Err.invalidInstructionData s := by
  rcases unchanged ix len s with ⟨b,op⟩|no
  · exact (bad b ((complete im size).mp op).1).elim
  · exact no

theorem refused {code : UInt64} (im : BytesAt s ix msg) (size : len.toNat = msg.length) :
    decode ix len s = .err code t ↔
      (∀ b, ¬ Format msg b) ∧ code = Err.invalidInstructionData ∧ t = s := by
  constructor
  · intro op
    have bad : ∀ b, ¬ Format msg b := by
      intro b fmt
      rw [(complete im size).mpr ⟨fmt,rfl⟩] at op
      cases op
    rw [invalid im size bad] at op
    cases op
    exact ⟨bad,rfl,rfl⟩
  · rintro ⟨bad,rfl,rfl⟩
    exact invalid im size bad

/-- Extra bytes cannot change the parsed tuple, including when an
individual instruction has enough trailing bytes for another word. -/
theorem append (fmt : Format msg packed) (extra : Bytes) :
    Format (msg ++ extra) packed ∧ revision (msg ++ extra) = revision msg ∧
      (packed = true → id (msg ++ extra) = id msg) := by
  have wide := fits fmt
  have same (off : Nat) (hi : off+8 ≤ msg.length) :
      PlaceTerms.word (msg ++ extra) off = PlaceTerms.word msg off := by
    unfold PlaceTerms.word Wire.read
    rw [List.drop_append_of_le_length (by omega),
      List.take_append_of_le_length (by rw [List.length_drop];omega)]
  refine ⟨⟨?_,?_⟩,same 8 wide,?_⟩
  · rw [List.take_append_of_le_length (by omega),fmt.1]
  · rw [List.length_append]
    exact Nat.le_trans fmt.2 (Nat.le_add_right ..)
  · intro yes
    subst packed
    exact same 16 fmt.2

end Program.CancelShape
