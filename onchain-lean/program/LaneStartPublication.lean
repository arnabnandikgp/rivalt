import LaneStartQuery

namespace Program.LaneStartPublication
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck LaneStartWire
open AccountView (keyPtr dataPtr)
variable {s t u : SvmState} {r k ip b a pid n disc : Ptr} {reg market pos book price : Raw}
    {find : Find} {id : Key}

open LaneStartSearch LaneStartPublished LaneStartPublishedData LaneStartQuery

abbrev bookTag : Ptr := 0xde553e5b23792279
abbrev priceTag : Ptr := 0x4b2724533d7f6b32

theorem bookParts :
    LaneStartAccess.bookBinding r k ip b = (do
      LaneStartAccess.published b (dataPtr r+110) 619 bookTag
      bookQuery r k ip b) := by
  simp only [bookQuery,bookFields]
  rfl

theorem priceParts :
    LaneStartAccess.priceBinding r b a = (do
      LaneStartAccess.published a (dataPtr r+110) 82 priceTag
      priceQuery r b a) := by
  simp only [priceQuery,priceFields]
  rfl

def BoundBook (find : Find) (reg market pos book : Raw) :=
  Valid book (key reg 110) 619 bookTag ∧
    find (key reg 110) (bookSeeds reg pos) = some (book.account.key,byte book 9) ∧
    Book reg market pos book

def BoundPrice (find : Find) (reg book price : Raw) :=
  Valid price (key reg 110) 82 priceTag ∧
    find (key reg 110) (MakerInitRule.priceSeeds book) = some (price.account.key,byte price 9) ∧
    Price book price

theorem equivalent :
    publications find reg market pos book price = true ↔
      BoundBook find reg market pos book ∧ BoundPrice find reg book price := by
  have bt : encode 8 bookTag.toNat = MakerRule.bookTag := rfl
  have pt : encode 8 priceTag.toNat = MakerRule.priceTag := rfl
  simp only [publications,published,BoundBook,BoundPrice,Book,Price,Valid,Bool.and_eq_true,
    Bool.not_eq_true',beq_iff_eq,decide_eq_true_eq,bt,pt]
  grind

theorem bookSpec (hr : MakerHeader.Image s r reg) (h : LaneStartPublished.Image s b book)
    (hk : Address.Stored s (keyPtr k) market.account.key)
    (hi : Address.Stored s (keyPtr ip) pos.account.key)
    (rs : reg.data.length = 215) (room : 96 ≤ s.stackSp.toNat)
    (svc : bookResult s r ip = find (key reg 110) (bookSeeds reg pos)) :
    Spec s (LaneStartAccess.bookBinding r k ip b s) 96 (BoundBook find reg market pos book) := by
  have prog : AccountImage.KeyAt s (dataPtr r+110) (key reg 110) := AccountImage.asKey hr.bytes 110 (by omega)
  rw [bookParts,BoundBook,← svc]
  apply MakerBound.guarded (header h prog (by decide))
  intro valid
  have ls : book.data.length = 619 := valid.2.2.2.1
  have hiSp := s.stackSp.toNat_lt
  have top : (s.stackSp-96).toNat+96 = s.stackSp.toNat := by
    rw [u64_sub_toNat_noWrap (by exact room),show (96:Ptr).toNat = 96 by rfl];omega
  have addr : (s.stackSp-96+56).toNat = (s.stackSp-96).toNat+56 :=
    u64_add_ofNat_toNat_noWrap (k:=56) (by omega)
  rw [bookCheck,bookResult]
  exact lookup (fun _ step => bookFrame room step) (fun _ fr =>
    bookData (MakerHeader.later hr fr) (MakerHeader.later h.header fr) (keyAfter hk fr)
      (keyAfter hi fr) rs ls (by omega))

theorem priceSpec (hr : MakerHeader.Image s r reg) (hb : MakerHeader.Image s b book)
    (h : LaneStartPublished.Image s a price) (rs : reg.data.length = 215) (ls : book.data.length = 619)
    (room : 80 ≤ s.stackSp.toNat)
    (svc : priceResult s r b = find (key reg 110) (MakerInitRule.priceSeeds book)) :
    Spec s (LaneStartAccess.priceBinding r b a s) 80 (BoundPrice find reg book price) := by
  have prog : AccountImage.KeyAt s (dataPtr r+110) (key reg 110) := AccountImage.asKey hr.bytes 110 (by omega)
  rw [priceParts,BoundPrice,← svc]
  apply MakerBound.guarded (header h prog (by decide))
  intro valid
  have ps : price.data.length = 82 := valid.2.2.2.1
  have hiSp := s.stackSp.toNat_lt
  have top : (s.stackSp-80).toNat+80 = s.stackSp.toNat := by
    rw [u64_sub_toNat_noWrap (by exact room),show (80:Ptr).toNat = 80 by rfl];omega
  have addr : (s.stackSp-80+40).toNat = (s.stackSp-80).toNat+40 :=
    u64_add_ofNat_toNat_noWrap (k:=40) (by omega)
  rw [priceCheck,priceResult]
  exact lookup (fun _ step => priceFrame room step) (fun _ fr =>
    priceData (MakerHeader.later hb fr) (MakerHeader.later h.header fr) ls ps (by omega))

def check (r k ip b a : Ptr) : SolanaM Unit := do
  LaneStartAccess.bookBinding r k ip b
  LaneStartAccess.priceBinding r b a

theorem checked (hr : MakerHeader.Image s r reg) (hb : LaneStartPublished.Image s b book)
    (ha : LaneStartPublished.Image s a price) (hk : Address.Stored s (keyPtr k) market.account.key)
    (hi : Address.Stored s (keyPtr ip) pos.account.key)
    (rs : reg.data.length = 215) (room : 176 ≤ s.stackSp.toNat)
    (books : bookResult s r ip = find (key reg 110) (bookSeeds reg pos))
    (prices : ∀ t, Frame s t 96 → priceResult t r b = find (key reg 110) (MakerInitRule.priceSeeds book)) :
    Spec s (check r k ip b a s) 176 (publications find reg market pos book price = true) := by
  have bound := bookSpec hr hb hk hi rs (by omega) books
  rw [check,equivalent]
  refine combine (b:=80) bound ?_
  intro t ok fr
  have ls : book.data.length = 619 := (bound.iff.mp ⟨t,ok⟩).1.2.2.2.1
  have depth := fr.level
  exact priceSpec (MakerHeader.later hr fr) (MakerHeader.later hb.header fr)
    (LaneStartPublished.later ha fr) rs ls (by omega) (prices t fr)

end Program.LaneStartPublication
