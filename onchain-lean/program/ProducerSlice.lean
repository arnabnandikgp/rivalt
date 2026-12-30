import ProducerFormat

namespace Program.ProducerSlice
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OwnerScratch EventBuffer ProducerRule ProducerFormat
variable {s : SvmState} {d : Ptr} {b : Raw}

/-- One descriptor followed by the 32-byte service result. -/
abbrev base (s : SvmState) := s.stackSp-48

structure Space (s : SvmState) : Prop where
  room : 48 < s.stackSp.toNat
  aligned : (base s).toNat % 8 = 0

def args (s : SvmState) (d : Ptr) (b : Raw) :=
  pair {s with stackSp := base s} (base s) 0 (AccountView.dataPtr d) (size b)

theorem top (h : Space s) : (base s).toNat + 48 = s.stackSp.toNat := by
  have room := h.room
  unfold base
  rw [u64_sub_toNat_noWrap (by change 48 ≤ _;omega),show (48:Ptr).toNat = 48 by rfl]
  omega

theorem built (h : Space s) (d : Ptr) (b : Raw) :
    Sized 48 s (args s d b) (base s) (RegisterSlices.desc (AccountView.dataPtr d) (size b)) := by
  have init := startAt 48 s (base s) (Nat.le_of_eq (top h))
  have one := wide init ((base s)+0) (AccountView.dataPtr d) rfl (by decide)
  exact wide one ((base s)+(0+8)) (size b) (by simp [width]) (by simp [width])

theorem gathered (h : Space s) (im : View s d b) :
    (args s d b).hasNullSlice (base s) 1 = false ∧
    (args s d b).readSliceVec (base s) 1 = b.data := by
  have lim := s.stackSp.toNat_lt
  have bound := top h
  have result := built h d b
  have all := result.bytes
  rw [← List.append_nil (RegisterSlices.desc _ _)] at all
  obtain ⟨a,n,_⟩ := RegisterSlices.header all (by omega)
  have below : Below s (args s d b) (base s) := ⟨rfl,result.keeps⟩
  have input := EventBuffer.read (keepInput im.bytes im.above below).data
  have hi := im.above
  have room := h.room
  have nz : AccountView.dataPtr d ≠ 0 := by
    intro eq
    change s.stackSp.toNat ≤ (AccountView.dataPtr d).toNat at hi
    rw [eq,UInt64.toNat_zero] at hi
    omega
  simp only [SvmState.hasNullSlice,SvmState.readSliceVec,a,n]
  constructor
  · simp [nz]
  · rw [List.append_nil,size,UInt64.toNat_ofNat',Nat.mod_eq_of_lt im.fit]
    exact input

end Program.ProducerSlice
