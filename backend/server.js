const express = require('express');
const mongoose = require('mongoose');
const cors = require('cors');
require('dotenv').config();

const { requireApiKey } = require('./middleware/auth');
const invoiceRoutes = require('./routes/invoices');
const adminRoutes = require('./routes/admin');

const app = express();
const PORT = process.env.PORT || 5000;

// Restrict CORS to explicitly configured origins (native mobile apps send no Origin header)
const allowedOrigins = (process.env.ALLOWED_ORIGINS || '')
  .split(',')
  .map(s => s.trim())
  .filter(Boolean);

app.use(
  cors({
    origin: (origin, callback) => {
      if (!origin) return callback(null, true); // mobile/native clients
      if (allowedOrigins.includes(origin)) return callback(null, true);
      if (
        process.env.NODE_ENV !== 'production' &&
        /^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/i.test(origin)
      ) {
        return callback(null, true);
      }
      return callback(new Error('Not allowed by CORS'));
    }
  })
);
app.use(express.json({ limit: '1mb' }));

// Connect to MongoDB
mongoose
  .connect(process.env.MONGO_URI, {
    useNewUrlParser: true,
    useUnifiedTopology: true
  })
  .then(() => console.log('MongoDB connected'))
  .catch(err => console.error('MongoDB connection error:', err.message));

// Public health check
app.get('/', (req, res) => {
  res.json({ status: 'ok', message: 'EwayBill API is running' });
});

// Protected invoice & admin routes
app.use('/api/invoices', requireApiKey, invoiceRoutes);
app.use('/invoices', requireApiKey, invoiceRoutes);
app.use('/api/admin', requireApiKey, adminRoutes);
app.use('/admin', requireApiKey, adminRoutes);

app.listen(PORT, () => {
  console.log(`Server running on port ${PORT}`);
});
