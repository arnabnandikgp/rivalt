import Venue.SlotWire

/-! Schema-7 owner decisions over the received bytes. Exact signer and PDA
results are runtime inputs. Counts, keys, revisions and edits are part of the
relation. Separate the account contract from the financial conditions. -/
namespace Venue.OwnerContract
open Wire CashAccounts CashWire RiskWire

abbrev Result := List Raw × List Bytes

def Active (r : Runtime) (o m : Raw) : Prop :=
  o.signer ∧ m.account.writable ∧ m.account.program = r.clearing ∧
  m.data.length = 1698 ∧ m.data.take 8 = [152,17,142,195,80,196,161,48] ∧
  byte m 8 = 7 ∧ byte m 82 = 0 ∧ read m.data 150 4 ≤ 16 ∧ key m 42 = o.account.key ∧
  r.derive (.margin o.account.key (UInt32.ofNat (read m.data 74 4))) (byte m 9) = some m.account.key

def Child (r : Runtime) (o m p : Raw) : Prop :=
  Active r o m ∧ byte m 78 = 0 ∧ byte m 79 = 0 ∧ p.account.writable ∧
  p.account.program = r.clearing ∧ p.data.length = 157 ∧
  p.data.take 8 = [103,169,71,192,114,182,83,62] ∧ byte p 8 = 7 ∧ byte p 44 = 0 ∧
  key p 10 = m.account.key ∧
  r.derive (.isolated m.account.key (UInt32.ofNat (read p.data 53 4))
    (UInt16.ofNat (read p.data 42 2))) (byte p 9) = some p.account.key

def Clear (m : Raw) : Prop :=
  word m 91 = 0 ∧ word m (154 + 96*read m.data 150 4) = 0 ∧
  ∀ i, i < read m.data 150 4 →
    read m.data (154 + 96*i + 4) 72 = 0 ∧ read m.data (154 + 96*i + 84) 12 = 0

def Flat (p : Raw) : Prop := read p.data 57 72 = 0 ∧ read p.data 137 12 = 0

theorem active_iff (r : Runtime) (o m : Raw) : Owner.margin r o m = true ↔ Active r o m := by
  simp [Owner.margin,Active,and_assoc]

theorem child_iff (r : Runtime) (o m p : Raw) : Owner.isolated r o m p = true ↔ Child r o m p := by
  simp [Owner.isolated,Child,active_iff,and_assoc]

theorem clear_iff (m : Raw) : Owner.clear m = true ↔ Clear m := by
  simp [Owner.clear_iff,Clear,slotClear]

theorem flat_iff (p : Raw) : Owner.flat p = true ↔ Flat p := by
  simp [Owner.flat,Flat]

def CanAttach (r : Runtime) (o m a : Raw) (id : UInt32) : Prop :=
  Active r o m ∧ byte m 78 = 1 ∧ a.account.program = r.clearing ∧ a.executable = false ∧
  a.data.length = 83 ∧ a.data.take 8 = [219,190,213,55,0,227,198,154] ∧ byte a 8 = 7 ∧
  key a 10 = key m 10 ∧ byte a 46 = 1 ∧ r.derive (.market id) (byte a 9) = some a.account.key ∧
  word m (154 + 96*read m.data 150 4) = 0 ∧ read m.data 150 4 < 16 ∧
  id.toNat ∉ (Membership.slots m).map Prod.fst

def Attached (r : Runtime) (o m a : Raw) (z : Result) : Prop :=
  let id := UInt32.ofNat (read a.data 42 4)
  CanAttach r o m a id ∧ ∃ seq : UInt64, seq.toNat = (word m 101).toNat + 1 ∧
    z = ([o,{m with data := (put (write64 m.data 101 seq) 150
      (Membership.pack (Membership.insert (Membership.fresh id) (Membership.slots m))))},a],[])

theorem guarded (p : Prop) [Decidable p] (u : Unit) : (guard p : Option Unit) = some u ↔ p := by
  cases u
  by_cases h : p <;> simp [guard, h, failure]

theorem attach_iff (r : Runtime) (now : Clock) (o m a : Raw) (z : Result) :
    Membership.dispatch r now [116,223,191,72,63,82,23,90] [o,m,a] = some z ↔
    Attached r o m a z := by
  have length : (Membership.slots m).length = read m.data 150 4 := by simp [Membership.slots]
  simp [Membership.dispatch,Membership.run,Option.bind_eq_some_iff,guarded]
  simp [Membership.update,Attached,CanAttach,schema,
    Option.bind_eq_some_iff,Prod.exists,Membership.add_iff,active_iff,length,and_assoc]
  grind

def Retired (r : Runtime) (o m : Raw) (z : Result) : Prop :=
  Active r o m ∧ byte m 79 = 0 ∧ Clear m ∧ word m 83 = 0 ∧ read m.data 99 2 = 0 ∧
    ∃ seq : UInt64, seq.toNat = (word m 101).toNat + 1 ∧
      z = ([o,{m with data := put (write64 m.data 101 seq) 82 [1]}],[])

theorem retire_iff (r : Runtime) (now : Clock) (o m : Raw) (z : Result) :
    Membership.dispatch r now [235,101,189,179,81,132,201,101] [o,m] = some z ↔
    Retired r o m z := by
  simp [Membership.dispatch,Owner.dispatch,Option.bind_eq_some_iff,guarded,
    active_iff,Owner.retireMargin,clear_iff,Retired]
  grind

def Closed (r : Runtime) (o m p : Raw) (z : Result) : Prop :=
  Child r o m p ∧ word p 45 = 0 ∧ Flat p ∧ 0 < read m.data 99 2 ∧
    ∃ g seq : UInt64, g.toNat = (word p 129).toNat + 1 ∧ seq.toNat = (word m 101).toNat + 1 ∧
      z = ([o,{m with data := put (write64 m.data 101 seq) 99 (encode 2 (read m.data 99 2 - 1))},
        {p with data := put (write64 p.data 129 g) 44 [1]}],[])

theorem close_iff (r : Runtime) (now : Clock) (o m p : Raw) (z : Result) :
    Membership.dispatch r now [59,143,135,241,48,167,78,170] [o,m,p] = some z ↔
    Closed r o m p z := by
  simp [Membership.dispatch,Owner.dispatch,Option.bind_eq_some_iff,guarded,
    Prod.exists,child_iff,Owner.retirePosition,flat_iff,Closed]
  grind

def Delegated (r : Runtime) (now : Clock) (o m : Raw) (ix : Bytes) (z : Result) : Prop :=
  let address := BitVec.ofNat 256 (read ix 8 32)
  let expiry := signed ix 40 8
  let flags := UInt8.ofNat (read ix 48 1)
  Active r o m ∧
  ((flags = 0 ∧ address = 0 ∧ expiry = 0) ∨
    (0 < flags ∧ flags ≤ (if byte m 79 == 1 then 15 else 7) ∧ address ≠ 0 ∧ now.time < expiry)) ∧
  ∃ seq : UInt64, seq.toNat = (word m 101).toNat + 1 ∧
    z = ([o,{m with data := put (write64 m.data 101 seq) 109 (ix.drop 8)}],[])

theorem delegate_iff (r : Runtime) (now : Clock) (o m : Raw) (ix : Bytes) (z : Result)
    (tag : ix.take 8 = [242,30,46,76,108,235,128,181]) (size : ix.length = 49) :
    Membership.dispatch r now ix [o,m] = some z ↔ Delegated r now o m ix z := by
  have other : ix ≠ [116,223,191,72,63,82,23,90] := by intro h; simp [h] at size
  simp [Membership.dispatch,other,Owner.dispatch,tag,size,Option.bind_eq_some_iff,guarded,
    active_iff,Owner.delegate_iff,Delegated]
  grind

def Paid (src dst n l d : UInt64) : Prop :=
  0 < n.toNat ∧ src.toNat ≤ 1000000000000000 ∧ l.toNat + n.toNat = src.toNat ∧
  d.toNat = dst.toNat + n.toNat ∧ d.toNat ≤ 1000000000000000

def Sent (r : Runtime) (now : Clock) (o m d : Raw) (n : UInt64) (z : Result) : Prop :=
  Active r o m ∧ Active r o d ∧ m.account.key ≠ d.account.key ∧
  key m 10 = key d 10 ∧ Clear m ∧
  ∃ l t a b : UInt64, Paid (word m 83) (word d 83) n l t ∧
    a.toNat = (word m 101).toNat + 1 ∧ b.toNat = (word d 101).toNat + 1 ∧
    z = ([o,{m with data := write64 (write64 m.data 83 l) 101 a},
         {d with data := write64 (write64 d.data 83 t) 101 b}],
         [movement ⟨7,key m 10,UInt64.ofNat now.slot,a,3,o.account.key,
           m.account.key,d.account.key,n,l,t⟩])

theorem sameOwner (r : Runtime) (o m d : Raw) :
    Owner.shares r o m d = true ↔ Active r o m ∧ Active r o d ∧
      m.account.key ≠ d.account.key ∧ key m 10 = key d 10 ∧ Clear m := by
  simp [Owner.shares,active_iff,clear_iff,and_assoc]

theorem transfer_iff (r : Runtime) (now : Clock) (o m d : Raw) (ix : Bytes) (z : Result)
    (tag : ix.take 8 = [165,37,22,127,153,115,111,40]) (size : ix.length = 16) :
    Membership.dispatch r now ix [o,m,d] = some z ↔
      Sent r now o m d (UInt64.ofNat (read ix 8 8)) z := by
  have other : ix ≠ [116,223,191,72,63,82,23,90] := by intro h; simp [h] at size
  have bound : Custody.limit.toNat = 1000000000000000 := rfl
  simp [Membership.dispatch,other,Owner.dispatch,tag,size,Option.bind_eq_some_iff,guarded,
    sameOwner,Owner.internal_iff,Sent,Paid,bound,Owner.withWord]
  grind

def Moved (r : Runtime) (now : Clock) (o m p : Raw) (n : UInt64) (into : Bool) (z : Result) : Prop :=
  Child r o m p ∧ Clear m ∧ Flat p ∧
  ∃ l t s : UInt64, Paid (if into then word m 83 else word p 45)
      (if into then word p 45 else word m 83) n l t ∧ s.toNat = (word m 101).toNat + 1 ∧
    z = ([o,{m with data := write64 (write64 m.data 83 (if into then l else t)) 101 s},
         {p with data := write64 p.data 45 (if into then t else l)}],
         [movement ⟨7,key m 10,UInt64.ofNat now.slot,s,2,o.account.key,
           if into then m.account.key else p.account.key,if into then p.account.key else m.account.key,
           n,l,t⟩])

theorem move_iff (r : Runtime) (now : Clock) (o m p : Raw) (ix : Bytes) (z : Result)
    (tag : ix.take 8 = [32,128,119,131,82,186,232,187]) (size : ix.length = 17) :
    Membership.dispatch r now ix [o,m,p] = some z ↔
      read ix 16 1 ≤ 1 ∧ Moved r now o m p (UInt64.ofNat (read ix 8 8)) (read ix 16 1 == 1) z := by
  have other : ix ≠ [116,223,191,72,63,82,23,90] := by intro h; simp [h] at size
  have bound : Custody.limit.toNat = 1000000000000000 := rfl
  simp [Membership.dispatch,other,Owner.dispatch,tag,size,Option.bind_eq_some_iff,guarded,
    child_iff,Owner.isolated_iff,clear_iff,flat_iff,Moved,Paid,bound,Owner.withWord]
  grind

def Contract (r : Runtime) (now : Clock) (ix : Bytes) (xs : List Raw) (z : Result) : Prop :=
  match xs with
  | [o,m] =>
    (ix = [235,101,189,179,81,132,201,101] ∧ Retired r o m z) ∨
    (ix.take 8 = [242,30,46,76,108,235,128,181] ∧ ix.length = 49 ∧ Delegated r now o m ix z)
  | [o,m,d] =>
    (ix = [116,223,191,72,63,82,23,90] ∧ Attached r o m d z) ∨
    (ix = [59,143,135,241,48,167,78,170] ∧ Closed r o m d z) ∨
    (ix.take 8 = [165,37,22,127,153,115,111,40] ∧ ix.length = 16 ∧
      Sent r now o m d (UInt64.ofNat (read ix 8 8)) z) ∨
    (ix.take 8 = [32,128,119,131,82,186,232,187] ∧ ix.length = 17 ∧ read ix 16 1 ≤ 1 ∧
      Moved r now o m d (UInt64.ofNat (read ix 8 8)) (read ix 16 1 == 1) z)
  | _ => False

theorem pair (r : Runtime) (now : Clock) (ix : Bytes) (o m : Raw) (z : Result) :
    Membership.dispatch r now ix [o,m] = some z ↔ Contract r now ix [o,m] z := by
  by_cases h : ix = [235,101,189,179,81,132,201,101]
  · subst ix
    simpa [Contract] using retire_iff r now o m z
  by_cases k : ix.take 8 = [242,30,46,76,108,235,128,181] ∧ ix.length = 49
  · simpa [Contract,k.1,k.2,h] using delegate_iff r now o m ix z k.1 k.2
  have no : ¬ (ix.take 8 = [235,101,189,179,81,132,201,101] ∧ ix.length = 8) := by
    rintro ⟨a,b⟩
    rw [← b,List.take_length] at a
    contradiction
  simp only [Contract,h,false_and,false_or,← and_assoc,k]
  unfold Membership.dispatch
  split
  · simp
  · simp [Owner.dispatch, no,k,Option.bind_eq_some_iff,guarded]

theorem triple (r : Runtime) (now : Clock) (ix : Bytes) (o m d : Raw) (z : Result) :
    Membership.dispatch r now ix [o,m,d] = some z ↔ Contract r now ix [o,m,d] z := by
  by_cases h : ix = [116,223,191,72,63,82,23,90]
  · subst ix
    simpa [Contract] using attach_iff r now o m d z
  by_cases j : ix = [59,143,135,241,48,167,78,170]
  · subst ix
    simpa [Contract] using close_iff r now o m d z
  by_cases k : ix.take 8 = [165,37,22,127,153,115,111,40] ∧ ix.length = 16
  · simpa [Contract,h,j,k.1,k.2] using transfer_iff r now o m d ix z k.1 k.2
  by_cases l : ix.take 8 = [32,128,119,131,82,186,232,187] ∧ ix.length = 17
  · simpa [Contract,h,j,l.1,l.2] using move_iff r now o m d ix z l.1 l.2
  have no : ¬ (ix.take 8 = [59,143,135,241,48,167,78,170] ∧ ix.length = 8) := by
    rintro ⟨a,b⟩
    rw [← b,List.take_length] at a
    contradiction
  simp only [Contract,h,j,false_and,false_or,← and_assoc,k,l]
  simp [Membership.dispatch,h,Owner.dispatch,no,k,l,Option.bind_eq_some_iff,guarded]

theorem dispatch_iff (r : Runtime) (now : Clock) (ix : Bytes) (xs : List Raw) (z : Result) :
    Membership.dispatch r now ix xs = some z ↔ Contract r now ix xs z := by
  rcases xs with _|⟨o,_|⟨m,_|⟨d,_|⟨a,rest⟩⟩⟩⟩
  · unfold Membership.dispatch; split <;> simp [Contract,Owner.dispatch]
  · unfold Membership.dispatch; split <;> simp [Contract,Owner.dispatch]
  · exact pair r now ix o m z
  · exact triple r now ix o m d z
  · unfold Membership.dispatch; split <;> simp [Contract,Owner.dispatch]

def receipt (r : Runtime) (now : Clock) (ix : Bytes) (xs : List Raw) : Bool × Result :=
  let result := Membership.dispatch r now ix xs
  (result.isSome,result.getD (xs,[]))

theorem committed (r : Runtime) (now : Clock) (ix : Bytes) (xs : List Raw) (z : Result) :
    receipt r now ix xs = (true,z) ↔ Contract r now ix xs z := by
  rw [← dispatch_iff,receipt]
  cases Membership.dispatch r now ix xs <;> simp

theorem refused (r : Runtime) (now : Clock) (ix : Bytes) (xs : List Raw) :
    receipt r now ix xs = (false,xs,[]) ↔ ¬ ∃ z, Contract r now ix xs z := by
  simp only [← dispatch_iff,receipt]
  cases Membership.dispatch r now ix xs <;> simp

end Venue.OwnerContract
