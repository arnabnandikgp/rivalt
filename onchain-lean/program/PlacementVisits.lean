import PlacementTable

namespace Program.PlacementVisits
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectTable (Table)
open CollectMask (Tracked)
open PlacementTable (Header)
open AccountImage (KeyAt)
variable {s t : SvmState} {first n r pid used bits : Ptr} {xs : List Raw} {rec : Raw}
    {owner : Key} {keys : List Key}

def Loaded (xs : List Raw) (rec : Raw) (owner : Key) :=
  ∃ x, RiskWire.lookup xs (key rec 10) = some x ∧ Header x owner

theorem consume (tab : Table s first xs) (size : n.toNat = xs.length)
    (cap : xs.length ≤ 64) (distinct : (xs.map (·.account.key)).Nodup)
    (before : Tracked used xs keys) (data : BytesAt s r rec.data) (length : rec.data.length = 124)
    (program : KeyAt s pid owner) :
    PlacementExtras.consume first n r pid used s = .ok bits t ↔
      Loaded xs rec owner ∧ Tracked bits xs (key rec 10::keys) ∧ t = s := by
  have target : KeyAt s (r+10) (key rec 10) := AccountImage.asKey data 10 (by omega)
  have found := PlacementTable.result tab size target program
  simp only [PlacementExtras.consume,bind_ok_iff,pure_ok_iff]
  cases eq : RiskWire.lookup xs (key rec 10) with
  | none =>
    rw [eq] at found
    simp [Loaded,eq,found]
  | some row =>
    rw [eq] at found
    obtain ⟨i,lt,item,_,_,_,step⟩ := found
    have mark : Tracked (used ||| (1 <<< i)) xs (key rec 10::keys) := by
      rw [← (RiskWire.lookup_bound eq).2]
      exact CollectTracked.add distinct before item
        (CollectLookup.shift _ i (Nat.lt_of_lt_of_le lt cap))
    constructor
    · rintro ⟨j,u,success,same,final⟩
      obtain ⟨okay,rfl,rfl⟩ := (step j u).mp success
      exact ⟨⟨row,eq,okay⟩,same.symm ▸ mark,final⟩
    · rintro ⟨⟨a,matchKey,okay⟩,mask,final⟩
      rw [eq,Option.some.injEq] at matchKey
      subst a
      exact ⟨i,s,(step i s).mpr ⟨okay,rfl,rfl⟩,LegacyUse.unique mask mark,final⟩

theorem complete (size : n.toNat = xs.length) (cap : xs.length ≤ 64)
    (tracked : Tracked bits xs keys) :
    PlacementExtras.complete n bits = true ↔ ∀ a ∈ xs, a.account.key ∈ keys := by
  change (bits == CollectMask.mask n) = true ↔ _
  rw [beq_iff_eq,CollectMask.allBits _ _ (by omega),size]
  constructor
  · intro ok a mem
    obtain ⟨i,atIndex⟩ := List.mem_iff_getElem?.mp mem
    have lt : i < xs.length := (List.getElem?_eq_some_iff.mp atIndex).1
    obtain ⟨other,same,used⟩ := (tracked i).mp ((ok i).mpr lt)
    rw [atIndex,Option.some.injEq] at same
    exact same.symm ▸ used
  · intro all j
    rw [tracked]
    constructor
    · rintro ⟨_,item,_⟩;exact (List.getElem?_eq_some_iff.mp item).1
    · intro lt
      exact ⟨xs[j],List.getElem?_eq_getElem lt,all _ (List.getElem_mem lt)⟩

end Program.PlacementVisits
