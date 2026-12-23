const express = require('express');
const mongoose = require('mongoose');
const cors = require('cors');
require('dotenv').config();

const app = express();
const PORT = process.env.PORT || 5000;

// Middleware
app.use(cors());
app.use(express.json());

// Connect to MongoDB
mongoose.connect(process.env.MONGO_URI, {
  useNewUrlParser: true,
  useUnifiedTopology: true
})
.then(() => console.log('MongoDB connected'))
.catch(err => console.log(err));

// Routes
const invoiceRoutes = require('./routes/invoices');
app.use(cors({ origin: true })); // ensure wildcard CORS on all routes
app.use('/api/invoices', invoiceRoutes);
app.use('/invoices', invoiceRoutes); // support both mounted paths for deployed / local consistency

// Quick health check for deployment debugging
app.get('/', (req, res) => {
  res.json({ status: 'ok', message: 'EwayBill API is running' });
});

app.listen(PORT, () => {
  console.log(`Server running on port ${PORT}`);
});