import BankObservationFeed

namespace Program.BankObservationRequired
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents GovernInput GovernCheck BankWire BankTable BankAuthority ObserveMarkRoute
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {lookup : Derive} {i j n used : Nat}
open BankObserved OwnerScratch GovernLookup
variable {q pid d m st a code : Ptr} {profile : UInt8} {keys : Nat → Key}
open BankObservationInputs BankObservationFeed BankOriginal

structure Body (xs : List SerializedAccSpec) (id : Pubkey) : Prop where
  records : Records xs id
  feed : Feed xs (xs.length-1)
  funding : xs.length = 6 → Field xs 4 283 id

def Selected (xs : List SerializedAccSpec) (bs : Bytes) :=
  xs.length = 5 ∧ bs.take 8 = fiveTag ∨ xs.length = 6 ∧ bs.take 8 = sixTag

theorem distinct {id : Pubkey} (n : xs.length = 5 ∨ xs.length = 6) (body : Body xs id) :
    Unique xs := by
  intro i idx
  have cases : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = xs.length-1 ∨ (i = 4 ∧ xs.length = 6) := by omega
  rcases cases with rfl|rfl|rfl|rfl|rfl|⟨rfl,count⟩
  · exact body.records.domain.original
  · exact body.records.market.original
  · exact body.records.state.original
  · exact body.records.risk.original
  · exact body.feed.original
  · exact (body.funding count).original

theorem valid (wire : ValidSerializedInput s p xs len) : ValidSerializedInput (start s) p xs len :=
  ⟨wire.aboveAccLo,wire.noWrap,wire.lenLt64,wire.numAccsEq,wire.slotsValid,wire.ixLenEq⟩

theorem prefixBody (h : BankObserved.Input s p xs len) (room : 504 ≤ s.stackSp.toNat)
    (n : xs.length = 6) (first : auth (slots p xs 5 len) 2 (start s) = .ok () t)
    (acc : fund (slots p xs 5 len) t = .ok () u) (last : refresh (slots p xs 5 len) (ptr s) u = .ok () v) :
    Body xs (receiver s p xs len) := by
  obtain ⟨records,f⟩ := checks h (by omega) (by omega) first
  obtain ⟨cfg,g⟩ := BankObservationFunding.checked (by have := f.level;omega) acc
  exact ⟨records,by rw [n];exact BankObservationFeed.feed h (by omega) (compose f g) last,
    fun _ => BankDescriptor.passed h (by omega) f cfg⟩

theorem width (sel : Selected xs (message s p xs len)) : 8 ≤ len := by
  have size : (message s p xs len).length = len.toNat := BankWire.length ..
  apply UInt64.le_iff_toNat_le.mpr
  change 8 ≤ len.toNat
  rcases sel with ⟨_,tag⟩|⟨_,tag⟩
  · have h := congrArg List.length tag
    rw [List.length_take,show fiveTag.length = 8 by rfl] at h
    omega
  · have h := congrArg List.length tag
    rw [List.length_take,show sixTag.length = 8 by rfl] at h
    omega

theorem required (h : BankObserved.Input s p xs len) (room : 504 ≤ s.stackSp.toNat)
    (sel : Selected xs (message s p xs len)) (ok : Observe.entry p s = .ok () t) :
    Body xs (receiver s p xs len) := by
  have wide := width sel
  have bytes := BankWirePair.take (BankLayout.instruction h.wire h.low).2.1 8
  rcases sel with ⟨n,tag⟩|⟨n,tag⟩
  · rw [tag] at bytes
    rw [five (valid h.wire) wide n bytes,fiveRun] at ok
    obtain ⟨_,first,last⟩ := ok
    obtain ⟨records,f⟩ := checks h (by omega) (by omega) first
    exact ⟨records,by rw [n];exact BankObservationFeed.feed h (by omega) f last,fun eq => by omega⟩
  · rw [tag] at bytes
    rw [six (valid h.wire) wide n bytes,sixRun] at ok
    obtain ⟨_,_,_,first,acc,last,_⟩ := ok
    exact prefixBody h room n first acc last

end Program.BankObservationRequired
