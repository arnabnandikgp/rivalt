import MakerQuoteTime

namespace Program.MakerQuoteMeta
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerQuoteInput (Input)
open MakerQuoteTime (recent)
open FundReportInput (key32)
variable {s : SvmState} {p a ix clk : Ptr} {b r : Raw} {msg : Bytes} {e : MakerRule.Env}

def identity (p ix : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 ix 8) == 1) 6001
  requireKeyEq (ix+9) (p+42) 6001
  requireKeyEq (ix+41) (p+74) 6001
  requireKeyEq (ix+73) (p+106) 6001
  SolanaM.require ((← loadU32 ix 105) == (← loadU32 p 138)) 6001

def check (p a ix clk : Ptr) : SolanaM Unit := do
  let epoch ← loadU64 p 182
  SolanaM.require ((← loadU64 a 50) != 0 && (← loadU64 ix 109) == epoch &&
    (← loadU64 a 42) == epoch) 6003
  let slot ← loadU64 clk 0
  let atSlot ← loadU64 a 66
  let time ← loadU64 clk 32
  let atTime ← loadU64 a 74
  SolanaM.require (MakerQuoteTime.fresh slot atSlot time atTime (← loadU16 p 191).toUInt64) 6003

theorem time (h : Input s p a ix b r msg) (v : ObserveTime.Values s clk ⟨e.slot.toNat,e.unix⟩) :
    check p a ix clk s =
      if MakerQuoteRule.live e msg b r then .ok () s else .err 6003 s := by
  simp only [← MakerQuoteTime.live h v]
  have eq : check p a ix clk s =
      (SolanaM.require (MakerQuoteTime.current s p a ix) 6003 >>= fun _ =>
        (fun u => SolanaM.require (recent u p a clk) 6003 u)) s := by
    simp only [check,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,UInt64.add_zero]
    rfl
  rw [eq]
  cases MakerQuoteTime.current s p a ix
  · rfl
  change SolanaM.require (recent s p a clk) 6003 s = _
  cases recent s p a clk <;> rfl

theorem gate {a b c d f : Bool} {l m n z : SolanaM Unit}
    (one : l s = if b then .ok () s else .err 6001 s)
    (two : m s = if c then .ok () s else .err 6001 s)
    (three : n s = if d then .ok () s else .err 6001 s)
    (four : z s = if f then .ok () s else .err 6001 s) :
    (do
      SolanaM.require a 6001
      l
      m
      n
      z : SolanaM Unit) s =
      if a && b && c && d && f then .ok () s else .err 6001 s := by
  cases a
  · rfl
  rw [MakerClock.bind (show SolanaM.require true 6001 s = .ok () s by rfl)]
  cases b <;> cases c <;> cases d <;> simp [Bind.bind,SolanaM.bind,one,two,three,four]

theorem fields (h : Input s p a ix b r msg) :
    identity p ix s = if MakerQuoteRule.identity msg b then .ok () s else .err 6001 s := by
  have len := h.size
  have width := h.width
  have data := h.args.image
  have version : (s.readU8 (ix+8)).toNat = Wire.read msg 8 1 :=
    MakerShapeRead.byteAt data 8 (by omega)
  have id : (s.readU32 (ix+105)).toNat = Wire.read msg 105 4 := read32 data 105 (by omega)
  have want : (s.readU32 (p+138)).toNat = Wire.read b.data 138 4 := read32 h.book 138 (by omega)
  have fourth : (do SolanaM.require ((← loadU32 ix 105) == (← loadU32 p 138)) 6001 : SolanaM Unit) s =
      if s.readU32 (ix+105) == s.readU32 (p+138) then .ok () s else .err 6001 s := by
    change SolanaM.require (s.readU32 (ix+105) == s.readU32 (p+138)) 6001 s = _
    cases s.readU32 (ix+105) == s.readU32 (p+138) <;> rfl
  have op := gate (a := s.readU8 (ix+8) == 1) (f := s.readU32 (ix+105) == s.readU32 (p+138))
    (MakerQuoteIdentity.check data h.book 9 42 (by omega) (by omega))
    (MakerQuoteIdentity.check data h.book 41 74 (by omega) (by omega))
    (MakerQuoteIdentity.check data h.book 73 106 (by omega) (by omega)) fourth
  have eq : (s.readU8 (ix+8) == 1 && key32 msg 9 == key32 b.data 42 &&
      key32 msg 41 == key32 b.data 74 && key32 msg 73 == key32 b.data 106 &&
      s.readU32 (ix+105) == s.readU32 (p+138)) = MakerQuoteRule.identity msg b := by
    apply Bool.eq_iff_iff.mpr
    simp only [Bool.and_eq_true,beq_iff_eq,MakerQuoteIdentity.fields width len,and_assoc,
      ← UInt8.toNat_inj,← UInt32.toNat_inj,version,id,want]
    rfl
  rw [eq] at op
  exact op

end Program.MakerQuoteMeta
