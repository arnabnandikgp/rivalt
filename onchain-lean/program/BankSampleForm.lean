import BankSampleScratch

namespace Program.BankSampleForm
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundSampleAdmission FundSampleRoute
open GovernInput GovernLookup BankObserved BankOriginal OwnerScratch GovernCheck
variable {s t u v : SvmState} {p q len pid mp fp xp : Ptr} {xs ys : List SerializedAccSpec}
    {e : Env} {keys : Nat → Key} {post : Raw} {log : Bytes}

def Selected (len : Ptr) (ix : Bytes) := len = 168 ∧ ix.take 8 = FundSampleRoute.tag

theorem bad8 (wire : ValidSerializedInput s p xs len) (count : xs.length = 8)
    (bad : ¬ (len = 168 ∧ s.readU64 (OwnerPair.message p xs) = 0x2d4b651970b192c8)) :
    Fund.entry p s = .err Err.invalidAccountData s := by
  have num : Input.numAccounts p s = .ok 8 s := by
    simp only [Input.numAccounts,rawLoadU64,wire.numAccsEq,count]
    rfl
  have parse := wire.parse8_valid (by omega)
  by_cases size : len = 168
  · have sel : s.readU64 (OwnerPair.message p xs) ≠ 0x2d4b651970b192c8 := fun yes => bad ⟨size,yes⟩
    unfold OwnerPair.message at sel
    simp [Fund.entry,Fund.sampleEntry,Bind.bind,SolanaM.bind,num,parse,Owner.check,SolanaM.require,
      SolanaM.pure,SolanaM.fail,size,loadU64,rawLoadU64,ite_eq_right sel]
  simp [Fund.entry,Fund.sampleEntry,Bind.bind,SolanaM.bind,num,parse,Owner.check,SolanaM.require,
    SolanaM.fail,size]

theorem malformed (h : BankObserved.Input s p xs len) (count : xs.length = 8)
    (no : ¬ Selected len (message s p xs len)) :
    Fund.entry p s = .err Err.invalidAccountData s := by
  apply bad8 h.wire count
  rintro ⟨rfl,sel⟩
  have size : (message s p xs 168).length = 168 := BankWire.length ..
  exact no ⟨rfl,(AccountImage.tagEq (BankLayout.instruction h.wire h.low).2.1 (by omega) _).mp sel⟩

def inputRows (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) : Rows :=
  ⟨row s p xs 0,row s p xs 1,row s p xs 2,row s p xs 3,row s p xs 4,
    row s p xs 5,row s p xs 6,row s p xs 7⟩

structure Body (xs : List SerializedAccSpec) (id : Pubkey) : Prop where
  reporter : (descriptor xs 0).isDup = false
  domain : Field xs 1 82 id
  market : Field xs 2 83 id
  state : Field xs 3 51 id
  role : Field xs 4 88 id
  risk : Field xs 5 243 id
  funding : Field xs 6 283 id
  accumulator : Field xs 7 150 id

theorem distinct {id : Pubkey} (n : xs.length = 8) (body : Body xs id) : Unique xs := by
  intro i idx
  have cases : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 ∨ i = 6 ∨ i = 7 := by omega
  rcases cases with rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl
  · exact body.reporter
  · exact body.domain.original
  · exact body.market.original
  · exact body.state.original
  · exact body.role.original
  · exact body.risk.original
  · exact body.funding.original
  · exact body.accumulator.original

end Program.BankSampleForm
