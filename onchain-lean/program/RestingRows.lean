import RestingFields

namespace Program.RestingRows
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open RestingTerms (candidates)
open CollectSequence (bind)
open PackedBytes (atOffset)
open RestingFields (Live Earlier)
open RestingSplit (Split)
variable {s t u : SvmState} {p count quantity a b c : Ptr} {exact : Bool} {msg : Bytes} {i k : Nat}

def lots (msg : Bytes) (i : Nat) := Wire.read msg (i+36) 8

def Valid (msg : Bytes) (i : Nat) (quantity : UInt64) (exact : Bool) : Nat → Prop
  | 1 => Live msg i ∧ Split exact quantity.toNat (lots msg i) 0 0
  | 2 => Earlier msg i (i+44) ∧ Live msg i ∧ Live msg (i+44) ∧
      Split exact quantity.toNat (lots msg i) (lots msg (i+44)) 0
  | 3 => Earlier msg i (i+44) ∧ Earlier msg (i+44) (i+88) ∧ Live msg i ∧ Live msg (i+44) ∧
      Live msg (i+88) ∧ Split exact quantity.toNat (lots msg i) (lots msg (i+44)) (lots msg (i+88))
  | _ => False

theorem first {f g : SolanaM Unit} {P Q : Prop}
    (h : ∀ u, f s = .ok () u ↔ P ∧ u = s)
    (k : g s = .ok () t ↔ Q ∧ t = s) :
    (f >>= fun _ => g) s = .ok () t ↔ (P ∧ Q) ∧ t = s := by
  rw [bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨u,a,b⟩
    obtain ⟨ok,rfl⟩ := (h _).mp a
    exact ⟨⟨ok,(k.mp b).1⟩,(k.mp b).2⟩
  · rintro ⟨⟨ok,yes⟩,same⟩
    exact ⟨s,(h _).mpr ⟨ok,rfl⟩,k.mpr ⟨yes,same⟩⟩

theorem shift (p : Ptr) (i k : Nat) :
    atOffset p i + UInt64.ofNat k = atOffset p (i+k) := by
  rw [atOffset,atOffset,UInt64.ofNat_add,UInt64.add_assoc]

variable (im : BytesAt s p msg)
include im

theorem sized (wide : i+44 ≤ msg.length) :
    RestingTerms.single (atOffset p i) quantity exact s = .ok () t ↔ Valid msg i quantity exact 1 ∧ t = s := by
  rw [RestingTerms.single,Valid]
  apply first (fun _ => RestingFields.live im wide)
  have a : loadU64 (atOffset p i) 36 s = .ok (s.readU64 (atOffset p i+36)) s := rfl
  rw [bind a]
  have amt : (s.readU64 (atOffset p i+36)).toNat = lots msg i :=
    RestingFields.word im i 36 (by change i+36+8 ≤ _;omega)
  rw [RestingSplit.checked,amt,UInt64.toNat_zero]

theorem pair (wide : i+88 ≤ msg.length) :
    RestingTerms.pair (atOffset p i) quantity exact s = .ok () t ↔
      Valid msg i quantity exact 2 ∧ t = s := by
  rw [RestingTerms.pair,Valid,show atOffset p i+44 = atOffset p (i+44) from shift p i 44]
  apply first (fun _ => RestingFields.earlier im (by omega) (by omega))
  apply first (fun _ => RestingFields.live im (by omega))
  apply first (fun _ => RestingFields.live im (by omega))
  have a : loadU64 (atOffset p i) 36 s = .ok (s.readU64 (atOffset p i+36)) s := rfl
  have b : loadU64 (atOffset p i) 80 s = .ok (s.readU64 (atOffset p i+80)) s := rfl
  have one : (s.readU64 (atOffset p i+36)).toNat = lots msg i :=
    RestingFields.word im i 36 (by change i+36+8 ≤ _;omega)
  have two : (s.readU64 (atOffset p i+80)).toNat = lots msg (i+44) :=
    RestingFields.word im i 80 (by change i+80+8 ≤ _;omega)
  rw [bind a,bind b,RestingSplit.checked,one,two,UInt64.toNat_zero]

theorem triple (wide : i+132 ≤ msg.length) :
    RestingTerms.triple (atOffset p i) quantity exact s = .ok () t ↔
      Valid msg i quantity exact 3 ∧ t = s := by
  rw [RestingTerms.triple,Valid,show atOffset p i+44 = atOffset p (i+44) from shift p i 44,
    show atOffset p i+88 = atOffset p (i+88) from shift p i 88]
  apply first (fun _ => RestingFields.earlier im (by omega) (by omega))
  apply first (fun _ => RestingFields.earlier im (by omega) (by omega))
  apply first (fun _ => RestingFields.live im (by omega))
  apply first (fun _ => RestingFields.live im (by omega))
  apply first (fun _ => RestingFields.live im (by omega))
  have a : loadU64 (atOffset p i) 36 s = .ok (s.readU64 (atOffset p i+36)) s := rfl
  have b : loadU64 (atOffset p i) 80 s = .ok (s.readU64 (atOffset p i+80)) s := rfl
  have c : loadU64 (atOffset p i) 124 s = .ok (s.readU64 (atOffset p i+124)) s := rfl
  have one : (s.readU64 (atOffset p i+36)).toNat = lots msg i :=
    RestingFields.word im i 36 (by change i+36+8 ≤ _;omega)
  have two : (s.readU64 (atOffset p i+80)).toNat = lots msg (i+44) :=
    RestingFields.word im i 80 (by change i+80+8 ≤ _;omega)
  have three : (s.readU64 (atOffset p i+124)).toNat = lots msg (i+88) :=
    RestingFields.word im i 124 (by change i+124+8 ≤ _;omega)
  rw [bind a,bind b,bind c,RestingSplit.checked,one,two,three]

theorem complete (wide : count.toNat ≤ 3 → i + count.toNat*44 ≤ msg.length) :
    candidates (atOffset p i) count quantity exact s = .ok () t ↔
      Valid msg i quantity exact count.toNat ∧ t = s := by
  rw [candidates]
  by_cases one : count = 1
  · subst count
    simp only [show (1:Ptr).toNat = 1 by rfl] at wide
    rw [beq_self_eq_true,ite_eq_left rfl]
    exact sized im (by omega)
  rw [beq_eq_false_iff_ne.mpr one,ite_eq_right (by decide)]
  by_cases two : count = 2
  · subst count
    simp only [show (2:Ptr).toNat = 2 by rfl] at wide
    rw [beq_self_eq_true,ite_eq_left rfl]
    exact pair im (by omega)
  rw [beq_eq_false_iff_ne.mpr two,ite_eq_right (by decide)]
  by_cases three : count = 3
  · subst count
    simp only [show (3:Ptr).toNat = 3 by rfl] at wide
    rw [beq_self_eq_true,ite_eq_left rfl]
    exact triple im (by omega)
  rw [beq_eq_false_iff_ne.mpr three,ite_eq_right (by decide)]
  have no : ¬Valid msg i quantity exact count.toNat := by
    rw [← UInt64.toNat_inj,show (1:Ptr).toNat = 1 by rfl] at one
    rw [← UInt64.toNat_inj,show (2:Ptr).toNat = 2 by rfl] at two
    rw [← UInt64.toNat_inj,show (3:Ptr).toNat = 3 by rfl] at three
    unfold Valid
    split <;> first | exact id | omega
  simp [require_ok_iff,no]

end Program.RestingRows
