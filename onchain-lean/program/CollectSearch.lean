import CollectDirectory

namespace Program.CollectSearch
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage

/-! An independent description of the serialized list of remaining
accounts. Indexing the list does not assume it is sorted by key. -/
def following (p : Ptr) (x : Raw) : Ptr :=
  p + ((UInt64.ofNat x.data.length + ABI.accStrideRoundAdd) &&& ABI.align8Mask)

structure Entry (s : SvmState) (p : Ptr) (x : Raw) : Prop where
  low : 0x400000000 ≤ p.toNat
  high : p.toNat+331 < 2^64
  marker : s.mem p = ABI.nonDupMarker
  key : AccountImage.KeyAt s (AccountView.keyPtr p) x.account.key
  length : s.readU64 (p+ABI.accDataLenOffset) = UInt64.ofNat x.data.length

def Entries (s : SvmState) (p : Ptr) : List Raw → Prop
  | [] => True
  | x :: xs => Entry s p x ∧ Entries s (following p x) xs

variable {s : SvmState} {p q n : Ptr} {x : Raw} {k : Key}

theorem advance (h : Entry s p x) :
    AccountView.nextCursor p s = .ok (following p x) s := by
  apply (nextCursor_ok_iff ..).mpr
  simp [h.marker,following,h.length]

theorem single (h : Entry s p x) (key : AccountImage.KeyAt s q k) (pos : n ≠ 0) :
    Collect.seek p q n s = if x.account.key == k then .ok n s
      else Collect.seek (following p x) q (n-1) s := by
  have valid : inputAddr p 88 s = .ok p s := inputAddr_ok h.low
    (by have := h.high;rw [show (88:Ptr).toNat = 88 by rfl];omega) s
  have marker : rawLoadU8 p s = .ok ABI.nonDupMarker s :=
    congrArg (fun a => SvmStep.ok a s) h.marker
  have same : pubkeyEq (AccountView.keyPtr p) q s = .ok (x.account.key == k) s := by
    apply (pubkeyEq_ok_iff ..).mpr
    refine ⟨?_,rfl⟩
    rw [Bool.eq_iff_iff,beq_iff_eq,decide_eq_true_eq,AccountImage.keyEq h.key key]
  have step : AccountView.nextPassed p s = .ok (following p x) s := by
    rw [AccountView.nextPassed_bind]
    simp only [Bind.bind,SolanaM.bind,valid,advance h]
  rw [Collect.seek,dite_eq_right pos]
  simp only [Bind.bind,SolanaM.bind,valid,marker,beq_self_eq_true,ite_true,same]
  split
  · rfl
  · simp only [SolanaM.bind,step]

def Stable (s t : SvmState) : Prop :=
  ∀ j : Ptr, 0x400000000 ≤ j.toNat → t.mem j = s.mem j

theorem skip {t : SvmState} (h : Entry s p x) (stable : Stable s t) (pos : n ≠ 0) :
    Input.skipAccounts p n t = Input.skipAccounts (following p x) (n-1) t := by
  have mark : t.readU8 p = ABI.nonDupMarker := (stable _ h.low).trans h.marker
  have high := h.high
  have low := h.low
  have posLen : (p+ABI.accDataLenOffset).toNat = p.toNat+80 :=
    u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
  have length : t.readU64 (p+ABI.accDataLenOffset) = s.readU64 (p+ABI.accDataLenOffset) := by
    apply MemBytes.readU64_of_mem_eq (by omega)
    exact fun j l _ => stable j (by omega)
  have go : AccountView.nextCursor p t = .ok (following p x) t := by
    apply (nextCursor_ok_iff ..).mpr
    rw [mark,length,h.length,ite_eq_left (by simp)]
    exact ⟨rfl,rfl⟩
  rw [Input.skipAccounts,dite_eq_right pos]
  simp only [Bind.bind,SolanaM.bind,go]

def Result (s : SvmState) (p n left : Ptr) (xs : List Raw) (x : Option Raw) : Prop :=
  left.toNat ≤ n.toNat ∧ match x with
  | none => left = 0
  | some a => 0 < left.toNat ∧ xs[(n-left).toNat]? = some a ∧ ∃ addr, Entry s addr a ∧
      ∀ t, Stable s t → Input.skipAccounts p (n-left) t = .ok addr t

theorem search (xs : List Raw) (key : AccountImage.KeyAt s q k)
    (accounts : Entries s p xs) (size : n.toNat = xs.length) :
    ∃ left, Collect.seek p q n s = .ok left s ∧ Result s p n left xs (RiskWire.lookup xs k) := by
  induction xs generalizing p n with
  | nil =>
    have zero : n = 0 := UInt64.toNat_inj.mp size
    subst n
    refine ⟨0,?_,Nat.le_refl _,rfl⟩
    rw [Collect.seek,dite_eq_left rfl]
    rfl
  | cons x xs ih =>
    rw [List.length_cons] at size
    have pos : n ≠ 0 := by intro he;rw [he,UInt64.toNat_zero] at size;omega
    obtain ⟨head,rest⟩ := accounts
    rw [single head key pos]
    have found : RiskWire.lookup (x :: xs) k =
        if x.account.key == k then some x else RiskWire.lookup xs k := by
      simp only [RiskWire.lookup,List.find?_cons]
      cases x.account.key == k <;> rfl
    rw [found]
    split
    · refine ⟨n,rfl,Nat.le_refl _,by omega,by simp,p,head,?_⟩
      intro t _
      rw [UInt64.sub_self,Input.skipAccounts,dite_eq_left rfl]
      rfl
    · have one : (1:Ptr).toNat = 1 := rfl
      have tail : (n-1).toNat = xs.length := by
        rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr (by omega)),one];omega
      obtain ⟨left,hit,bound,post⟩ := ih rest tail
      refine ⟨left,hit,by omega,?_⟩
      cases ok : RiskWire.lookup xs k with
      | none => rw [ok] at post; exact post
      | some a =>
        rw [ok] at post
        obtain ⟨nonzero,item,addr,entry,atIndex⟩ := post
        have index : (n-left).toNat = (n-1-left).toNat+1 := by
          rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr (by omega)),
            UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr bound)]
          omega
        refine ⟨nonzero,?_,addr,entry,?_⟩
        · rw [index,List.getElem?_cons_succ,item]
        intro t stable
        have nz : n-left ≠ 0 := by
          rw [Ne,← UInt64.toNat_inj,UInt64.toNat_zero,UInt64.toNat_sub_of_le _ _
            (UInt64.le_iff_toNat_le.mpr (by omega))]
          omega
        have swap : n-left-1 = n-1-left := by
          have diff := UInt64.toNat_sub_of_le n left (UInt64.le_iff_toNat_le.mpr (by omega))
          rw [← UInt64.toNat_inj,UInt64.toNat_sub_of_le (n-left) 1
            (UInt64.le_iff_toNat_le.mpr (by omega)),UInt64.toNat_sub_of_le (n-1) left
            (UInt64.le_iff_toNat_le.mpr bound)]
          omega
        rw [skip head stable nz,swap]
        exact atIndex t stable

end Program.CollectSearch
