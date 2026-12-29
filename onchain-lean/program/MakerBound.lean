import MakerIdentity

namespace Program.MakerBound
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
variable {s t u post : SvmState} {p book acc actor ix clk : Ptr} {e : MakerRule.Env}
    {q : Terms} {a b who : Raw} {msg : Bytes} {epoch prev anchor slot time code : Ptr}
open MakerDynamic
open GovernInput GovernCheck
variable {pid n tag buf off : Ptr} {used : Nat} {k : Key}

open MakerLookup MakerIdentity

theorem guarded {f g : SolanaM Unit} {P Q : Prop}
    (guard : ∀ t, f s = .ok () t ↔ P ∧ t = s) (rest : P → Spec s (g s) used Q) :
    Spec s ((f >>= fun _ => g) s) used (P ∧ Q) := by
  by_cases yes : P
  · exact GovernCheck.before guard (rest yes)
  have no (t : SvmState) : (f >>= fun _ => g) s ≠ .ok () t := by
    intro ok
    obtain ⟨⟨⟩,u,one,_⟩ := (bind_ok_iff ..).mp ok
    exact yes ((guard u).mp one).1
  exact ⟨⟨by rintro ⟨u,h⟩;exact (no u h).elim,fun h => (yes h.1).elim⟩,
    fun u ok => (no u ok).elim⟩

theorem bookBound (h : MakerHeader.Image s book b) (id : Address.Stored s pid e.program)
    (room : 104 ≤ s.stackSp.toNat)
    (service : 619 ≤ b.data.length → bookResult s book pid = e.address (bookSeeds b)) :
    Spec s (MakerPublish.book book pid s) 104 (bound e b 619 bookTag (bookSeeds b) = true) := by
  rw [bookParts]
  have guard := MakerHeader.record (tag := 0xde553e5b23792279) (n := 619) h id (by decide)
  have rest (yes : MakerHeader.Valid b e.program 619 0xde553e5b23792279) :
      Spec s ((bookKey book pid >>= fun _ => version book) s) 104
        (e.address (bookSeeds b) = some b.account.key ∧ byte b 8 = 1) := by
    have size : 619 ≤ b.data.length := yes.2.1
    have lookup := bookLookup (pid := pid) h.info.address room
    rw [service size] at lookup
    exact combine lookup (fun _ _ fr =>
      asSpec (supported (MakerHeader.later h fr) (by omega)))
  apply GovernCheck.change (guarded guard rest)
  simp only [bound,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,MakerHeader.Valid,and_assoc]
  rfl

theorem priceBound (h : MakerHeader.Image s acc a) (id : Address.Stored s pid e.program)
    (ref : Address.Stored s (name book) b.account.key) (room : 88 ≤ s.stackSp.toNat)
    (service : 82 ≤ a.data.length → priceResult s book acc pid = e.address (priceSeeds b a)) :
    Spec s (MakerPublish.price acc book pid s) 88
      (bound e a 82 priceTag (priceSeeds b a) = true ∧ key a 10 = b.account.key) := by
  rw [priceParts]
  have guard := MakerHeader.record (tag := 0x4b2724533d7f6b32) (n := 82) h id (by decide)
  have rest (yes : MakerHeader.Valid a e.program 82 0x4b2724533d7f6b32) :
      Spec s ((priceKey book acc pid >>= fun _ => link book acc >>= fun _ => version acc) s) 88
        (e.address (priceSeeds b a) = some a.account.key ∧ key a 10 = b.account.key ∧ byte a 8 = 1) := by
    have size : 82 ≤ a.data.length := yes.2.1
    have lookup := priceLookup (pid := pid) (book := book) h.info.address room
    rw [service size] at lookup
    exact combine lookup (fun _ _ fr =>
      GovernCheck.before (MakerIdentity.linked (MakerHeader.later h fr) (keyAfter ref fr) (by omega))
        (asSpec (supported (MakerHeader.later h fr) (by omega))))
  apply GovernCheck.change (guarded guard rest)
  simp only [bound,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,MakerHeader.Valid,and_assoc]
  rw [and_comm (a := key a 10 = b.account.key)]
  rfl

end Program.MakerBound
