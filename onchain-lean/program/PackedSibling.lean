import PackedOther

namespace Program.PackedSibling
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open PackedRule (pageSeeds reconciled indexed)
open AccountView (keyPtr dataPtr)
open GovernInput (below)
open GovernProof (Success)
open OwnerScratch (keepInput)
open GovernCheck (Spec)
open PackedOther (owned belongs)
open BankSlot (Slot)
variable {s t u : SvmState} {m pos pid : Ptr} {a b c other : Row} {rt : StartRule.Runtime}
    {len : Ptr} {r : Ptr} {n : UInt8} {used : Nat} {rest : List Row} {h : Ptr}

structure Context (s : SvmState) (r m pos pid : Ptr) (rt : StartRule.Runtime)
    (b c other : Row) (n : UInt8) : Prop where
  slot : Slot s r other.raw other.funds
  fit : other.raw.data.length < 2^64
  ma : Address.Stored s (keyPtr m) b.raw.account.key
  ip : Address.Stored s (keyPtr pos) c.raw.account.key
  data : BytesAt s (dataPtr pos) c.raw.data
  high : s.stackSp.toNat ≤ (dataPtr pos).toNat
  len : c.raw.data.length = 157
  id : Address.Stored s pid rt.env.program
  low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  room : 120 ≤ s.stackSp.toNat
  service : owned rt other.raw → belongs other.raw b c n → PackedFind.result s (dataPtr r) pid =
    rt.find (pageSeeds b.raw c.raw (byte other.raw 106))

theorem combine : indexed rt b.raw c.raw other.raw n ↔
    owned rt other.raw ∧ belongs other.raw b c n ∧
    rt.find (pageSeeds b.raw c.raw (byte other.raw 106)) =
      some (other.raw.account.key,byte other.raw 9) := by
  simp only [indexed,owned,belongs,and_assoc]

theorem next {f g : SolanaM Unit} {P Q : Prop}
    (guard : ∀ t, f s = .ok () t ↔ P ∧ t = s) (rest : P → Spec s (g s) used Q) :
    Spec s ((f >>= fun _ => g) s) used (P ∧ Q) := by
  by_cases h : P
  · exact GovernCheck.before guard (rest h)
  · constructor
    · simp [Success,bind_ok_iff,guard,h]
    · intro t op
      obtain ⟨⟨⟩,_,ok,_⟩ := (bind_ok_iff ..).mp op
      exact False.elim (h ((guard _).mp ok).1)

theorem checked (q : Context s r m pos pid rt b c other n) :
    Spec s (PackedStart.sibling r m pos pid n s) 120
      (reconciled rt b.raw c.raw n [other] = true) := by
  have high := Nat.le_trans q.low q.slot.high
  rw [PackedOther.parts,PackedObligation.sibling,combine]
  rw [and_assoc,@and_assoc (belongs other.raw b c n) _ _]
  apply next (fun _ => PackedOther.shape q.id q.slot q.fit)
  intro own
  have size := own.2.2
  · apply next (fun _ => PackedOther.fields q.ma q.ip q.slot.data size)
    intro valid
    have ok := PackedFind.checked (pid := pid) q.room q.slot.info.address q.slot.data high size
    rw [q.service own valid] at ok
    apply GovernCheck.combine (b := 0) ok
    intro t _ f
    have last (u : SvmState) := PackedDecoded.complete (t := u)
      (keepInput q.slot.data high (below f)) size (keepInput q.data q.high (below f)) q.len
    refine ⟨?_,?_⟩
    · simp only [Success,last]
      exact ⟨fun ⟨_,a,b,_⟩ => ⟨a,b⟩,fun ⟨a,b⟩ => ⟨_,a,b,rfl⟩⟩
    · intro u op
      obtain ⟨_,_,rfl⟩ := (last _).mp op
      exact ⟨rfl,fun _ _ => rfl,rfl⟩

end Program.PackedSibling
