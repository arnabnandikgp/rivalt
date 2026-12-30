import BankRetireRequest

namespace Program.BankRetireLedger
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankPair BankWire BankCalls
variable {xs : List SerializedAccSpec} {r : Runtime} {keys : Nat → Key}
    {addr dst : SerializedAccSpec} {sender margin result : Raw}
    (env : BankOwner.Environment s p xs len r) (serial : BankAlias.Canonical xs keys)
    (size : 8 ≤ len) (tag : (message s p xs len).take 8 = OwnerRetire.closeTag)
open BankOwnerNames
open AttachmentRisk OwnerBook

theorem preservedSlots (size : margin.data.length = 1698)
    (ok : Venue.Owner.closeMargin margin = some result) :
    Membership.slots result = Membership.slots margin := by
  obtain ⟨_,_,_,_,rev,_,rfl⟩ := Venue.Owner.retireMargin.mp ok
  have len := length64 margin.data 101 rev (by omega)
  apply sameSlots
  simp only
  rw [untouchedSuffix _ _ _ _ (by decide) (by omega),write64,
    untouchedSuffix _ _ _ _ (by rw [width];decide) (by omega)]

def Cohort (m : Raw) (book : Book) :=
  (rows book m).filter (fun x => x.leg.q != 0)

theorem absent (clear : BankPolicy.empty margin) (book : Book) :
    Cohort margin book = [] := by
  apply List.filter_eq_nil_iff.mpr
  intro row live
  rw [BankFlat.leg clear row live]
  decide

/- All the other positions and settlement terms are arbitrary. The account
frame leaves them untouched. Markets may use different prices and indices. -/
structure Stable (margin result : Raw) (book : Book) : Prop where
  slots : Membership.slots result = Membership.slots margin
  before : BankExit.Neutral margin book
  after : BankExit.Neutral result book
  noOld : Cohort margin book = []
  noNew : Cohort result book = []
  noFunding : ∀ x ∈ rows book result, x.leg = ⟨0,0,0,0,0⟩
  conserved : ∀ mid (otherLots otherClaims settlement external : Int),
    otherLots + total book margin mid lots = 0 →
    otherClaims + total book margin mid marked - settlement + external = 0 →
    otherLots + total book result mid lots = 0 ∧
    otherClaims + total book result mid marked - settlement + external = 0

theorem stable (h : BankExit.Retired margin result) (size : margin.data.length = 1698)
    (ok : Venue.Owner.closeMargin margin = some result) (book : Book) :
    Stable margin result book := by
  obtain ⟨old,new⟩ := BankExit.balanced h book
  refine ⟨preservedSlots size ok,old,new,absent h.2.2.1 book,absent h.2.2.2 book,
    fun x mem => BankFlat.leg h.2.2.2 x mem,?_⟩
  intro mid others claims settle extra a b
  rw [(old.2 mid).1] at a
  rw [(old.2 mid).2.1] at b
  rw [(new.2 mid).1,(new.2 mid).2.1]
  exact ⟨a,b⟩

end Program.BankRetireLedger
