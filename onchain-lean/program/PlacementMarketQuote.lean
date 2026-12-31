import PlacementMarketRead

namespace Program.PlacementMarketQuote
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Portfolio (Row)
open PlacementWireImage (Bank row)
open PlacementWireReceipt (finish)
open PlacementBudgetRead (output)
open PlacementMarketRead (Footprint amount)
open PlaceShape (bit byteAt)
open PlacementCharge (lots limit fee reduce)
variable {s : SvmState} {ctx slot ix a cash prior : Ptr} {pre post : List Row} {sibling : Bool}
    {msg raw : Bytes} {risk : Raw}

/-- The sibling collector supplies the sum of debit, weighted margin
and the restriction flag. No fee, preview, funding decision or quantity
constraint is assumed at the selected market. -/
structure Ready (s : SvmState) (ctx slot a ix : Ptr) (raw msg : Bytes) (risk : Raw)
    (pre post : List Row) (sibling : Bool) : Prop where
  bank : Bank s slot a ix raw msg risk
  stack : s.stackSp.toNat ≤ (ctx+160).toNat
  slotLo : (ctx+160).toNat+96 ≤ slot.toNat
  riskLo : (ctx+160).toNat+96 ≤ a.toNat
  balance : PlacementAppend.Balance s (ctx+160) (pre ++ post)
  flag : (s.readU64 (ctx+16) != 0) = sibling
  valid : PlacementGateTerms.Rows (pre ++ row raw risk :: post)

def expected (msg raw : Bytes) (risk : Raw) (cash prior : Ptr) (pre post : List Row) (sibling : Bool) :=
  PlacementCharge.quote msg cash.toNat prior.toNat pre post (row raw risk)
    (bit risk.data 213 != 0 || sibling)

theorem decode (r : Ready s ctx slot a ix raw msg risk pre post sibling) (cash prior : Ptr) :
    expected msg raw risk cash prior pre post sibling =
      (amount s ctx ix a cash prior pre post (row raw risk)).map
        (fun n => (n-prior.toNat-fee msg,n)) := by
  have h := r.bank
  have size := h.size
  have width := h.width
  have qty : (s.readU64 (ix+68)).toNat = Wire.read msg 68 8 := read64 h.im 68 (by omega)
  have lim : (s.readU64 (ix+11)).toNat = Wire.read msg 11 8 := read64 h.im 11 (by omega)
  have fees : (s.readU64 (ix+84)).toNat = Wire.read msg 84 8 := read64 h.im 84 (by omega)
  have gen : (s.readU64 (ix+108)).toNat = Wire.read msg 108 8 := read64 h.im 108 (by omega)
  have red : s.mem (ix+10) = bit msg 10 := byteAt h.im 10 (by omega)
  have side : s.mem (ix+67) = bit msg 67 := byteAt h.im 67 (by omega)
  have state : s.mem (a+213) = bit risk.data 213 := byteAt h.snapshot 213 (by omega)

  rw [expected,PlacementCharge.quote,ite_eq_right (fun e => e h.marketId)]
  simp only [amount,PlacementPricing.expected,qty,lim,fees,gen,red,side,state,r.flag,
    UInt64.toNat_zero,Int.natCast_zero]
  cases ans : PlacementPreview.reserve cash.toNat 0 prior.toNat pre post (row raw risk)
      (lots msg) (limit msg) (fee msg) (Wire.read msg 108 8)
      (bit risk.data 213 != 0 || sibling) (reduce msg) <;>
    simp only [lots,limit,fee,reduce,PlacementCostModel.signed,beq_iff_eq] at ans ⊢ <;>
    rw [ans] <;> rfl

theorem run (h : Ready s ctx slot a ix raw msg risk pre post sibling) (cash prior : Ptr) :
    ∃ t, Footprint s t ctx ∧ PlacementMarkets.price ctx slot ix a cash prior s =
      finish t (expected msg raw risk cash prior pre post sibling) := by
  have f := h.bank
  have data := PlacementWireImage.fields f.position f.len f.snapshot f.width f.valid h.slotLo h.riskLo
  obtain ⟨t,fr,done⟩ := PlacementMarketRead.run (by have := f.room;omega) h.stack
    h.balance data h.valid ix cash prior
  refine ⟨t,fr,?_⟩
  rw [done,finish,decode h]
  cases amount s ctx ix a cash prior pre post (row raw risk) <;> rfl

theorem refused (h : Ready s ctx slot a ix raw msg risk pre post sibling) :
    (∃ t, PlacementMarkets.price ctx slot ix a cash prior s = .err 6012 t) ↔
      expected msg raw risk cash prior pre post sibling = none := by
  obtain ⟨t,_,op⟩ := run h cash prior
  cases q : expected msg raw risk cash prior pre post sibling <;> simp [op,q,finish,output]

theorem approved (h : Ready s ctx slot a ix raw msg risk pre post sibling) (n : Ptr) :
    (∃ t, PlacementMarkets.price ctx slot ix a cash prior s = .ok n t) ↔
      ∃ charge, PlacementCharge.Accepted msg cash.toNat prior.toNat pre post (row raw risk)
        (bit risk.data 213 != 0 || sibling) charge n.toNat := by
  obtain ⟨t,_,op⟩ := run h cash prior
  simp only [← PlacementCharge.exactQuote]
  change _ ↔ ∃ charge, expected msg raw risk cash prior pre post sibling = some (charge,(n.toNat : Int))
  cases q : expected msg raw risk cash prior pre post sibling with
  | none => simp [op,q,finish,output]
  | some pair =>
    obtain ⟨riskCost,total⟩ := pair
    have bounds := PlacementCharge.funded q
    have fits : 0 ≤ total ∧ total.toNat < 2^64 := by omega
    simp only [op,q,finish,Option.map_some,output,SvmStep.ok.injEq,Option.some.injEq,Prod.mk.injEq]
    simp only [← UInt64.toNat_inj,UInt64.toNat_ofNat',Nat.mod_eq_of_lt fits.2]
    constructor
    · rintro ⟨_,eq,_⟩
      exact ⟨riskCost,rfl,by omega⟩
    · rintro ⟨_,_,eq⟩
      exact ⟨t,by omega,rfl⟩

end Program.PlacementMarketQuote
