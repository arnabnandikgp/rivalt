import ReleasePayStore

namespace Program.ReleaseLedger
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents

/-! Collection already reclassified the charge. Only a nonzero
charge consumes a ledger revision during release. -/
def run (ctx lp : Ptr) : SolanaM Unit := do
  if (← loadU64 ctx 144) != 0 then Owner.bump lp 68

def allowed (l : Raw) (amount : Nat) :=
  amount ≤ read l.data 44 8 ∧ read l.data 44 8 + read l.data 60 8 + read l.data 52 8 ≤ 10^15

def staged (l : Raw) (amount : Nat) : Raw :=
  if amount = 0 then l else
    {l with data := put (put l.data 44 (encode 8 (read l.data 44 8 - amount))) 60 (encode 8 (read l.data 60 8 + amount))}

def complete (l : Raw) (amount : Nat) : Option Raw :=
  if amount = 0 then some l else
    (Transfer.next (word l 68)).map fun seq =>
      let w := staged l amount
      {w with data := write64 w.data 68 seq}

variable {s : SvmState} {ctx lp charged : Ptr} {l out : Raw} {amount : Nat}

theorem host (admit : amount ≠ 0 → allowed l amount) :
    Venue.Release.credit l amount = complete l amount := by
  by_cases z : amount = 0
  · simp [Venue.Release.credit,complete,z]
  obtain ⟨le,total⟩ := admit z
  simp [Venue.Release.credit,complete,staged,z,le,total,guard]
  cases Transfer.next (word l 68) <;> rfl

theorem data (sz : l.data.length = 76) (amount : Nat) :
    (staged l amount).data.length = 76 ∧ word (staged l amount) 68 = word l 68 := by
  unfold staged
  split
  · exact ⟨sz,rfl⟩
  · let xs := encode 8 (read l.data 44 8-amount)
    let ys := encode 8 (read l.data 60 8+amount)
    have x : xs.length = 8 := width ..
    have y : ys.length = 8 := width ..
    have a : 44+xs.length ≤ l.data.length := by omega
    have len := (overwrite l.data xs 44 a).1
    have b : 60+ys.length ≤ (put l.data 44 xs).length := by omega
    refine ⟨(overwrite _ _ _ b).1.trans (len.trans sz),?_⟩
    unfold word
    rw [disjointPut _ _ _ _ _ b (.inr (by omega)),disjointPut _ _ _ _ _ a (.inr (by omega))]

structure Input (s : SvmState) (ctx lp : Ptr) (l : Raw) (amount : Nat) : Prop where
  image : BytesAt s lp (staged l amount).data
  size : l.data.length = 76
  admitted : amount ≠ 0 → allowed l amount
  charge : (s.readU64 (ctx+144)).toNat = amount

structure Post (s t : SvmState) (lp : Ptr) (out : Raw) : Prop where
  image : BytesAt t lp out.data
  size : out.data.length = 76
  frame : ∀ j : Ptr, ¬ inSpanNat lp 76 j → t.mem j = s.mem j
  level : t.stackSp = s.stackSp
  quiet : traceOf t = traceOf s

theorem route (h : Input s ctx lp l amount) :
    run ctx lp s = if amount = 0 then .ok () s else
      match Transfer.next (word l 68) with
      | none => .err 6010 s
      | some seq => .ok () (s.writeU64 (lp+68) seq) := by
  obtain ⟨sz,rev⟩ := data h.size amount
  have read : s.readU64 (lp+68) = word l 68 := (OwnerRead.wordAt h.image 68 (by omega)).trans rev
  have nz : ((s.readU64 (ctx+144)) != 0) = true ↔ amount ≠ 0 := by
    rw [bne_iff_ne,Ne,← UInt64.toNat_inj,h.charge,UInt64.toNat_zero]
  rw [run,CollectSequence.bind (show loadU64 ctx 144 s = .ok (s.readU64 (ctx+144)) s from rfl)]
  by_cases z : amount = 0
  · rw [ite_eq_right (mt nz.mp (fun no => no z)),ite_eq_left z];rfl
  · rw [ite_eq_left (nz.mpr z),ite_eq_right z,OwnerProof.bumpStep,read]
    rfl

theorem result (h : Input s ctx lp l amount) :
    match Venue.Release.credit l amount with
    | none => run ctx lp s = .err 6010 s
    | some ledger => ∃ t, run ctx lp s = .ok () t ∧ Post s t lp ledger := by
  rw [host h.admitted,complete,route h]
  by_cases z : amount = 0
  · simp only [ite_eq_left z]
    have im := h.image
    rw [staged,ite_eq_left z] at im
    exact ⟨s,rfl,im,h.size,fun _ _ => rfl,rfl,rfl⟩
  simp only [ite_eq_right z]
  cases step : Transfer.next (word l 68) with
  | none => rfl
  | some seq =>
    have len := (data h.size amount).1
    have fit : 68+8 ≤ (staged l amount).data.length := by omega
    have ok := StoreImage.word h.image 68 seq fit
    have count := (length64 _ _ seq fit).trans len
    refine ⟨s.writeU64 (lp+68) seq,rfl,ok.data,count,?_,rfl,rfl⟩
    intro j out
    exact ok.frame j (by rw [count];exact out)

end Program.ReleaseLedger
